{ pkgs, lib, config, isWork, ... }:
# Secrets tooling. The sops-nix home-manager module itself is wired in
# modules/home/default.nix; this file owns the CLI side and, later, the secret
# declarations.
#
# Stage 2A (now): tools only. Nothing is declared, so the sops-nix module stays
# inert on both hosts and this changes nothing but $PATH.
#
# Key model, for whoever reads this next:
#   - One age identity PER MACHINE at ~/.config/sops/age/keys.txt, created there
#     with `age-keygen` and never copied anywhere. Adding a machine means adding
#     its PUBLIC key to .sops.yaml and running `sops updatekeys` — no private
#     material ever moves between machines.
#   - Plus one offline recovery identity kept in the password manager and on no
#     machine at all, so losing a laptop never means losing the secrets.
#
# Not derived from the SSH key via ssh-to-age, deliberately: ~/.ssh/id_ed25519
# is passphrase-protected, so nothing could decrypt unattended at activation.
# A dedicated age key also survives SSH key rotation.
{
  home.packages = with pkgs; [
    sops        # edit/re-key encrypted files
    age         # age-keygen, and the backend sops uses here
    ssh-to-age  # not used by the key model above, but the usual first thing
                # reached for when debugging why a recipient cannot decrypt
  ];

  # keyFile has no default in the home-manager module, so it must be explicit.
  # pathNotInStore: this is a real path on the machine, never copied to /nix.
  sops.age.keyFile = "${config.home.homeDirectory}/.config/sops/age/keys.txt";

  # Personal homelab SSH hosts, beast only — the work machine is deliberately
  # not a recipient of secrets/personal.yaml, so it could not decrypt this even
  # if it were declared.
  #
  # These two Host blocks predate this config and were silently lost when
  # home-manager took ownership of ~/.ssh/config; they survived only in
  # ~/.ssh/config.hm-backup until being migrated here.
  #
  # Kept as one encrypted blob: adding a host changes only personal.yaml, while
  # the runtime template below supplies the shared non-secret SSH defaults.
  sops.secrets = lib.optionalAttrs (!isWork) {
    ssh_config = {
      sopsFile = ../../secrets/personal.yaml;
      # Template input; keep the separately materialised payload private too.
      mode = "0400";
    };
  };

  # LazySSH reads ~/.ssh/config itself but does not follow OpenSSH Include
  # directives. Render one ordinary config file at activation so it sees the
  # encrypted personal hosts, while only a SOPS placeholder is stored in Nix.
  #
  # LazySSH also writes to this rendered file, and the next activation would
  # overwrite its edits, so `just switch` first runs scripts/ssh-sync.sh to
  # copy the Host blocks back into the payload. That script strips the fixed
  # text below by pattern: keep the two in step.
  sops.templates = lib.optionalAttrs (!isWork) {
    ssh_config = {
      path = "${config.home.homeDirectory}/.ssh/config";
      mode = "0600";
      # The two Rex Includes are the ssh guard programs.rex would add through
      # programs.ssh (see rex.nix). They must come before every Host block:
      # the guard is a Match block, and ssh keeps the first TERM it sees.
      content = ''
        # Rex ssh guard: the account's own guard, then the packaged one.
        Include ${config.home.homeDirectory}/.config/rex/ssh_config
        Include ${config.programs.rex.package}/share/rex/ssh_config.d/50-rex.conf

        ${config.sops.placeholder.ssh_config}

        # Git-only host configuration lives in a separate Include so LazySSH
        # does not present github.com as an interactive server.
        Include ~/.ssh/config.git

        Host *
          AddKeysToAgent yes
          ForwardAgent no
          ServerAliveCountMax 3
          ServerAliveInterval 60
      '';
    };
  };
}
