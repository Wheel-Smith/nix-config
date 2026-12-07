# Which host to build. Detected from the username rather than the hostname,
# because nix-darwin deliberately does not set the hostname on the work Mac
# (the MDM owns it), so `scutil --get LocalHostName` would be unpredictable.
#
# Override with `just host=<name> switch` if you ever need to force one.
host := if `id -un` == "rattatui" { "beast" } else { "work" }

# Rex tab status for long runs (modules/home/rex.nix). Empty where rex-status
# isn't installed (the work Mac, a fresh machine), so recipes run unwrapped.
rex_status := if `command -v rex-status || true` != "" { "rex-status wrap switch --" } else { "" }

# List available recipes (default when you just run `just`)
default:
    @just --list

# Validate the flake evaluates cleanly
check:
    nix flake check

# Preview what would change without activating
build:
    darwin-rebuild build --flake .#{{host}}

# Show what would change (package versions, etc.)
diff:
    nix store diff-closures /run/current-system ./result

# ssh-sync runs first because activation re-renders ~/.ssh/config on beast,
# which would otherwise discard hosts added or edited in LazySSH.
#
# Apply the configuration, then confirm the activation actually finished.
#
# The drift check is two symlink reads, so it cannot produce a false positive.
# It exists because activation sets the system profile early but updates
# /run/current-system as its very last step: if a step in between fails (most
# likely `brew bundle`), the two disagree and the switch has silently applied
# only part of itself. That state is otherwise invisible until something
# downstream looks stale days later.
switch: ssh-sync
    {{rex_status}} sudo darwin-rebuild switch --flake .#{{host}}
    @./scripts/switch-applied.sh

# First-ever activation on a fresh machine (darwin-rebuild not on PATH yet)
bootstrap-switch:
    sudo nix run nix-darwin -- switch --flake .#{{host}}

# NOTE: edits take effect only after `just switch` — sops-nix materialises the
# decrypted copy at activation, not when the file is written.
#
# sops exits 200 when the editor closes with no change made. That is a normal
# outcome, not a failure, so it must not surface as a recipe error.
#
# Edit an encrypted secret ($EDITOR opens plaintext, re-encrypted on save)
secrets file="personal":
    @sops secrets/{{file}}.yaml || test $? -eq 200

# Show what a secret currently decrypts to, without editing it
secrets-show file="personal":
    @sops --decrypt secrets/{{file}}.yaml

# Save LazySSH's host edits into secrets/personal.yaml (also runs before switch)
ssh-sync:
    @./scripts/ssh-sync.sh

# Show which keys can decrypt a secret
secrets-keys file="personal":
    @grep -A1 'recipient:' secrets/{{file}}.yaml | grep -o 'age1[0-9a-z]*'

# Check for collisions BEFORE the first switch on a machine that isn't fresh
preflight:
    ./scripts/preflight.sh {{host}}

# Assert the activated system matches the config (run after `just switch`)
verify:
    ./scripts/verify-host.sh {{host}}

# See modules/home/omniwm/default.nix for why the defaults are vendored.
# Refuses a symlink: that is our own generated file, not OmniWM's defaults.
# Anything changed in the OmniWM GUI before capturing is captured too.
#
# Vendor OmniWM's first-launch settings.toml as defaults for this version
omniwm-capture:
    #!/usr/bin/env bash
    set -euo pipefail
    src="${XDG_CONFIG_HOME:-$HOME/.config}/omniwm/settings.toml"
    [ -f "$src" ] || { echo "no $src yet — launch OmniWM once first" >&2; exit 1; }
    [ -L "$src" ] && { echo "$src is the Nix-managed symlink, not OmniWM's own defaults" >&2; exit 1; }
    version="$(nix eval --raw .#darwinConfigurations.{{host}}.pkgs.omniwm.version)"
    dest="modules/home/omniwm/defaults-$version.toml"
    cp "$src" "$dest"
    git add "$dest"
    echo "captured $dest — now run: just switch"

# Reads the live settings.toml, so it reflects what OmniWM is actually using.
#
# List OmniWM's assigned hotkeys (optionally filtered, e.g. `just omniwm-keys focus`)
omniwm-keys filter="":
    @nix eval --impure --raw --expr 'let d = builtins.fromTOML (builtins.readFile (builtins.getEnv "HOME" + "/.config/omniwm/settings.toml")); in builtins.concatStringsSep "\n" (map (h: "${h.binding}|${h.id}") (builtins.filter (h: (h.binding or "Unassigned") != "Unassigned") d.hotkeys))' \
      | awk -F'|' '{printf "%-34s %s\n",$1,$2}' | grep -i -- "{{filter}}"

# Roll back to the previous generation
rollback:
    sudo darwin-rebuild rollback

# Updates go through GitHub's API, which allows few unauthenticated requests
# per hour (shared by everyone on the same IP), so they hit "API rate limit
# exceeded". gh's token, when gh is logged in, lifts that limit. It goes in through
# NIX_CONFIG at run time, never into the store or a config file.
gh_nix_config := 'if t=$(gh auth token 2>/dev/null); then export NIX_CONFIG="access-tokens = github.com=$t"; fi'

# Update all flake inputs and re-lock
update:
    {{gh_nix_config}}; nix flake update

# Update a single input, e.g. `just update-input nixpkgs`
update-input input:
    {{gh_nix_config}}; nix flake update {{input}}

# Upgrade installed formulae/casks. Do NOT run `brew update` here: nix-homebrew
# pins taps as read-only /nix/store paths (mutableTaps = false), so `brew
# update`'s `git pull` fails with "Permission denied". The taps only move
# forward via `just update` (bumps the homebrew-core/-cask flake inputs) +
# `just switch` (nix-homebrew relinks the taps to those new commits) — run
# this recipe after switch so brew sees the freshly relinked taps.
brew-upgrade:
    brew upgrade
    brew upgrade --cask

# Determinate owns the Nix install (see modules/darwin/gc.nix), so neither
# `nix flake update` nor `darwin-rebuild switch` ever upgrades Nix itself; only
# this does. It fetches the latest Determinate Nix and restarts the daemon, and
# does nothing when already current. Security fixes ship this way, e.g. 3.24.1
# (Brotli CVE-2026-111497).
#
# Upgrade Nix itself (the Determinate daemon and CLI)
nix-upgrade:
    sudo determinate-nixd upgrade
    nix --version

# Update everything: Nix itself first (so the switch runs on it), then inputs, switch, brew
upgrade: nix-upgrade update switch brew-upgrade

# Format all Nix files (requires nixpkgs-fmt / alejandra in your packages)
fmt:
    nix fmt

# Delete generations older than 7 days instead of everything
clean:
    sudo nix-collect-garbage --delete-older-than 7d
    nix-collect-garbage --delete-older-than 7d

# Show current system generations
generations:
    darwin-rebuild --list-generations
