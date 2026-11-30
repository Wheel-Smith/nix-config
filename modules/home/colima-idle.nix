{ config, lib, pkgs, ... }:
# Stop Colima VMs that have nothing running, so you never have to.
#
# A running VM keeps every page of RAM it has touched until it stops
# (containers.nix), even when its containers are long gone. Starting is
# already automatic (`devpod up` starts the workspace's VM); this is the other
# half:
#
#   colima-stop-if-idle [profile...]   stop each running VM with 0 containers
#                                      (all eligible VMs when none are named)
#
# It runs after every `devpod stop|delete <name>` (devpod.nix), and every
# 15 minutes from launchd as a safety net (log:
# ~/Library/Logs/colima-idle-stop.log). The launchd run is stricter, so it
# never stops a VM mid-task:
#   - it stops a VM only if it was also empty at the previous run (15+ min);
#   - it skips the whole run while devpod, docker or colima is running on the
#     Mac, which covers image builds (no container runs during a build) and
#     VMs that are still starting.
#
# Kubernetes profiles are never touched: their pods are not Docker
# containers, so "0 containers" would be wrong there.
let
  colima = config.services.colima;
  eligible = lib.attrNames (lib.filterAttrs (_: p: !(p.settings.kubernetes.enabled or false)) colima.profiles);
  docker = lib.getExe' pkgs.docker-client "docker";
  jq = lib.getExe pkgs.jq;
  colimaBin = lib.getExe colima.package;
  # colimaHomeDir is relative to $HOME (".colima"); docker needs a full path.
  colimaHome = if lib.hasPrefix "/" colima.colimaHomeDir then colima.colimaHomeDir
    else "${config.home.homeDirectory}/${colima.colimaHomeDir}";
  state = "${config.xdg.stateHome}/colima-idle";

  script = pkgs.writeShellScriptBin "colima-stop-if-idle" ''
    set -u
    strict=0
    if [ "''${1:-}" = --strict ]; then strict=1; shift; fi
    eligible=" ${lib.concatStringsSep " " eligible} "
    if [ $# -gt 0 ]; then profiles="$*"; else profiles=$eligible; fi

    # Any devpod/docker CLI, or a VM start, in progress. (Not limactl: its
    # hostagent runs for as long as any VM is up.) Full command lines, so ps.
    # shellcheck disable=SC2009
    if [ $strict = 1 ] && ps -u "$(id -u)" -o args= \
        | grep -qE '(^|/)\.?(devpod|docker|docker-compose)(-wrapped)?( |$)|(^|[/-])colima(-wrapped)? (start|restart)( |$)'; then
      echo "$(date '+%F %T') busy (devpod/docker/colima running), skipping"
      exit 0
    fi

    running=$(${colimaBin} list -j 2>/dev/null | ${jq} -r 'select(.status == "Running") | .name')
    mkdir -p ${state}
    for p in $profiles; do
      case $eligible in *" $p "*) ;; *) continue ;; esac
      if ! printf '%s\n' "$running" | grep -qxF -- "$p"; then rm -f "${state}/$p"; continue; fi
      # Fail closed: if the VM cannot be asked, it is not idle.
      if ! ids=$(DOCKER_HOST=unix://${colimaHome}/$p/docker.sock ${docker} ps -q); then
        echo "$(date '+%F %T') VM '$p': cannot list containers, leaving it running" >&2
        rm -f "${state}/$p"
        continue
      fi
      if [ -n "$ids" ]; then rm -f "${state}/$p"; continue; fi
      if [ $strict = 1 ] && [ ! -e "${state}/$p" ]; then
        touch "${state}/$p" # empty once; stop next time if still empty
        continue
      fi
      echo "$(date '+%F %T') VM '$p' has no running containers, stopping it"
      ${colimaBin} stop -p "$p" && rm -f "${state}/$p"
    done
  '';
in
{
  home.packages = [ script ];

  launchd.agents.colima-idle-stop = {
    enable = true;
    config = {
      ProgramArguments = [ "${script}/bin/colima-stop-if-idle" "--strict" ];
      StartInterval = 900;
      RunAtLoad = false;
      ProcessType = "Background";
      LowPriorityIO = true;
      StandardOutPath = "${config.home.homeDirectory}/Library/Logs/colima-idle-stop.log";
      StandardErrorPath = "${config.home.homeDirectory}/Library/Logs/colima-idle-stop.log";
    };
  };
}
