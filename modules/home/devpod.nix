{ config, lib, pkgs, isWork, ... }:
# DevPod: one CLI for every dev container, on the Colima VMs from
# containers.nix (and ctf.nix / the `deepseek` profile below).
#
#   devpod up <name>        build/start it (starts its Colima VM if needed)
#   devpod ssh <name>       shell in it
#   devpod stop <name>      stop it
#   devpod list             what exists
#   devpod up <name> --recreate     after editing its Dockerfile/devcontainer.json
#   devpod up <name> --ide vscode   open it in VS Code instead of a terminal
#
# Any other folder with a devcontainer.json works too:
#   devpod up ~/projects/foo --provider colima   (then `devpod up foo`)
#
# Each Colima profile is its own DevPod provider (`colima`, `colima-ctf`, ...),
# pinned to that VM's socket, so a workspace always lands in its VM no matter
# which docker context is active.
#
# ~/.devpod is DevPod's own mutable state (workspace list, provider cache), so
# it is not a Nix file: the activation step below sets the parts we care about
# on every switch, idempotently.
let
  home = config.home.homeDirectory;
  # This repo's checkout. The ctf lab builds from here.
  repo = "${home}/projects/nix-config";

  # Known workspaces: `devpod up <name>` works for these from the first run.
  # `hook` (optional) is a script run as `<hook> devpod <devpod args...>` with
  # DEVPOD_REAL set; it prepares the environment and then runs DevPod itself.
  #
  # All personal projects, so the work Mac has none: there DevPod is the same
  # CLI with the same defaults and providers, and a project is registered the
  # first time with `devpod up <path>` (then `devpod up <name>`).
  workspaces = lib.optionalAttrs (!isWork) {
    llmverse = { source = "${home}/projects/llmverse"; profile = "default"; };
    llm-sandbox = { source = "${home}/projects/llm-sandbox"; profile = "default"; };
    opencode-sandbox = { source = "${home}/projects/opencode-sandbox"; profile = "deepseek"; };
    # Keychain secrets, VPN address and the approval daemon have to exist
    # before compose runs, and must never be written to disk, so bin/ctf does
    # that part and then hands over to DevPod (see containers/ctf/README.md).
    ctf = {
      source = "${repo}/containers/ctf";
      profile = "ctf";
      hook = "${repo}/containers/ctf/bin/ctf";
    };
  };

  # Every Colima profile declared anywhere becomes a provider.
  profiles = lib.attrNames config.services.colima.profiles;
  providerName = p: if p == "default" then "colima" else "colima-${p}";
  # colimaHomeDir is relative to $HOME (".colima"). A relative socket only
  # worked when devpod happened to run from ~.
  colimaHome = let d = config.services.colima.colimaHomeDir; in
    if lib.hasPrefix "/" d then d else "${home}/${d}";
  socket = p: "${colimaHome}/${p}/docker.sock";

  devpod = pkgs.devpod;
  colima = lib.getExe config.services.colima.package;

  workspaceCases = lib.concatStrings (lib.mapAttrsToList (name: ws: ''
    ${lib.escapeShellArg name})
      source=${lib.escapeShellArg ws.source}
      profile=${lib.escapeShellArg ws.profile}
      hook=${lib.escapeShellArg (ws.hook or "")}
      ;;
  '') workspaces);

  wrapper = pkgs.writeShellScriptBin "devpod" ''
    real=${devpod}/bin/devpod
    # Belt and braces next to the TELEMETRY context option.
    export DEVPOD_DISABLE_TELEMETRY=true
    cmd=''${1:-}
    name=''${2:-}
    source="" profile="" hook=""

    # Shell completion (`devpod __complete ...`): straight to DevPod, never a
    # workspace hook or VM start on every <TAB>.
    case $cmd in __complete | __completeNoDesc) exec "$real" "$@" ;; esac

    # `devpod list` shows only workspaces created so far; also name the known
    # ones you can `devpod up` that do not exist yet.
    if { [ "$cmd" = list ] || [ "$cmd" = ls ]; } && [ $# -eq 1 ]; then
      "$real" list
      created=$("$real" list --output json 2>/dev/null)
      missing=""
      for n in ${lib.escapeShellArgs (lib.attrNames workspaces)}; do
        printf '%s' "$created" | grep -q "\"id\": *\"$n\"" || missing="$missing $n"
      done
      [ -n "$missing" ] && echo "  not created yet (devpod up <name>):$missing"
      exit 0
    fi

    # `devpod ssh` hands the container this terminal's TERM (it overrides
    # --set-env TERM). Straight from Ghostty that is xterm-ghostty, which no
    # container image has terminfo for, so tmux refuses to start ("missing or
    # unsuitable terminal") and vim/less misdraw. Inside the Mac's tmux it is
    # tmux-256color, which images do have.
    if [ "$cmd" = ssh ] && [ "''${TERM:-}" = xterm-ghostty ]; then
      export TERM=xterm-256color
    fi

    case $name in
    ${workspaceCases}
      *) exec "$real" "$@" ;;
    esac

    if [ "$profile" = default ]; then provider=colima; else provider=colima-$profile; fi

    case $cmd in
      up | build | ssh)
        # The workspace's VM must be up before DevPod talks to its socket.
        if ! ${colima} status -p "$profile" >/dev/null 2>&1; then
          echo "starting Colima VM '$profile'..." >&2
          ${colima} start -p "$profile" || exit 1
        fi
        ;;
    esac
    case $cmd in
      up | build)
        # `devpod up <name>` -> `devpod up <source> --id <name> --provider <p>`,
        # so it works before the workspace exists and always hits the right VM.
        shift 2
        set -- "$cmd" "$source" --id "$name" --provider "$provider" "$@"
        ;;
    esac

    # Compose workspaces keep their own project name (and so their volumes),
    # instead of DevPod's generated one.
    export COMPOSE_PROJECT_NAME=$name

    if [ -n "$hook" ]; then
      export DEVPOD_REAL=$real
      set -- "$hook" devpod "$@"
    else
      set -- "$real" "$@"
    fi
    case $cmd in
      stop | delete)
        # Then stop the VM too if nothing else runs on it (colima-idle.nix).
        rc=0
        "$@" || rc=$?
        if [ $rc -eq 0 ]; then colima-stop-if-idle "$profile"; fi
        exit $rc
        ;;
    esac
    exec "$@"
  '';

  # Sandboxes must not get the Mac's credentials: DevPod forwards the SSH agent,
  # adds your SSH keys to it, and injects git and docker credentials by default.
  contextOptions = {
    TELEMETRY = "false";
    SSH_AGENT_FORWARDING = "false";
    SSH_ADD_PRIVATE_KEYS = "false";
    SSH_INJECT_GIT_CREDENTIALS = "false";
    SSH_INJECT_DOCKER_CREDENTIALS = "false";
    GIT_SSH_SIGNATURE_FORWARDING = "false";
    GPG_AGENT_FORWARDING = "false";
    # DevPod adds `Host <name>.devpod` blocks to this file. Not ~/.ssh/config:
    # on beast that file is re-rendered by sops on every switch (secrets.nix),
    # and scripts/ssh-sync.sh would copy DevPod's blocks into the secret.
    SSH_CONFIG_PATH = "${home}/.devpod/ssh_config";
  };
  # zsh completion: DevPod's generated one (commands and flags, via
  # `devpod __complete`, which the wrapper passes straight through) renamed to
  # _devpod_cobra, behind a _devpod that also offers workspace names, which
  # DevPod itself never completes: created ones plus the known ones above.
  zshCompletion = pkgs.runCommand "devpod-zsh-completion" { } ''
    mkdir -p $out/share/zsh/site-functions
    f=$out/share/zsh/site-functions/_devpod
    {
      echo '#compdef devpod'
      sed -e '/^#compdef /d' -e '/^compdef /d' -e "/^# don't run the completion function/,\$d" \
        -e 's/_devpod\b/_devpod_cobra/g' -e 's/__devpod_debug/__devpod_cobra_debug/g' \
        ${devpod}/share/zsh/site-functions/_devpod
      cat <<'EOF'
    _devpod() {
      if (( CURRENT == 3 )) && [[ ''${words[2]} == (up|ssh|stop|delete|build|status|logs|recreate) ]]; then
        local -a names
        names=(''${(f)"$(command devpod list --output json 2>/dev/null | ${lib.getExe pkgs.jq} -r '.[].id' 2>/dev/null)"} ${lib.escapeShellArgs (lib.attrNames workspaces)})
        names=(''${(u)names})
        if [[ ''${words[2]} == up ]]; then
          _alternative "workspaces:workspace:(''${names[*]})" 'paths:folder:_files -/'
        else
          _describe -t workspaces workspace names
        fi
      else
        _devpod_cobra
      fi
    }
    _devpod "$@"
    EOF
    } > $f
  '';
in
{
  home.packages = [
    (pkgs.symlinkJoin {
      name = "devpod-wrapped";
      paths = [ wrapper zshCompletion ];
      postBuild = ''
        mkdir -p $out/share
        ln -s ${devpod}/share/bash-completion ${devpod}/share/fish $out/share/
      '';
    })
  ];

  home.activation.devpod = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    devpod_setup() {
      local d=${devpod}/bin/devpod jq=${lib.getExe pkgs.jq} have
      $d context set-options ${lib.concatStringsSep " " (lib.mapAttrsToList (k: v: "-o ${k}=${lib.escapeShellArg v}") contextOptions)} >/dev/null || return 1
      $d ide use none >/dev/null || return 1
      have=$($d provider list --output json 2>/dev/null || echo '{}')
      ${lib.concatMapStrings (p: ''
        if printf '%s' "$have" | $jq -e 'has("${providerName p}")' >/dev/null; then
          $d provider set-options ${providerName p} -o DOCKER_HOST=unix://${socket p} >/dev/null || return 1
        else
          $d provider add docker --name ${providerName p} -o DOCKER_HOST=unix://${socket p} >/dev/null || return 1
        fi
      '') profiles}
      # The last `provider add` becomes the default; the everyday VM should be.
      $d provider use colima >/dev/null || return 1
    }
    if [ -z "''${DRY_RUN:-}" ]; then
      devpod_setup || echo "devpod: setup failed; rerun the switch or check 'devpod provider list'" >&2
    fi
  '';

  # opencode-sandbox's VM (gluetun + opencode), personal Mac only. Like ctf, it
  # sees only its own project folder. Sizes match the VM that already exists,
  # so it is adopted as-is (disk only changes on a fresh VM).
  services.colima.profiles.deepseek = lib.mkIf (!isWork) {
    isService = false;
    settings = lib.recursiveUpdate config.services.colima.profiles.default.settings {
      cpu = 2;
      memory = 2;
      disk = 20;
      mounts = [ { location = "~/projects/opencode-sandbox"; writable = true; } ];
    };
  };
}
