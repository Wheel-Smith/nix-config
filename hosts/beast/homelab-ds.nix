{ lib, pkgs, username, ... }:
# Keep the homelab Synology's SMB shares mounted in Finder, over Tailscale.
#
# A Finder mount drops on logout, restart, and often after sleep or a network
# change, and Finder never brings it back. This agent checks every 60 s and
# remounts any share that is missing. It mounts through `osascript … mount
# volume`, which takes the password from the login Keychain, so no password is
# stored anywhere. Mount each share once by hand (⌘K, smb://homelab-ds) and
# tick "Remember this password in my keychain" first. Without a saved
# password, every run pops up a login dialog.
#
# When the NAS doesn't answer on 445 (Tailscale down, away from the tailnet)
# the run exits at once, so nothing ever blocks waiting for it.
#
# Never add the backup-* shares: they hold the restic repos.
# Docs: ~/projects/homelab/docs/hosts/homelab-ds.md
# Log: ~/Library/Logs/mount-homelab-ds.log
let
  host = "homelab-ds";
  shares = [ "Main" "gallery" "home" ];
  log = "/Users/${username}/Library/Logs/mount-homelab-ds.log";

  remount = pkgs.writeShellScript "mount-homelab-ds" ''
    set -u
    /usr/bin/nc -z -G 2 ${host} 445 2>/dev/null || exit 0
    for share in ${lib.escapeShellArgs shares}; do
      /sbin/mount -t smbfs | /usr/bin/grep -qiE "@${host}[^/]*/$share on " && continue
      /usr/bin/osascript -e "mount volume \"smb://${host}/$share\"" >/dev/null 2>&1 \
        || echo "$(/bin/date '+%F %T') mount $share failed"
    done
  '';
in
{
  # Through /bin/sh rather than the script itself: macOS pins a login item to
  # its executable, so a store path (new on every edit) would leave a fresh,
  # hash-named entry in System Settings > Login Items each time. See gc.nix.
  launchd.user.agents.mount-homelab-ds.serviceConfig = {
    ProgramArguments = [ "/bin/sh" "${remount}" ];
    RunAtLoad = true;
    StartInterval = 60;
    ProcessType = "Background";
    StandardOutPath = log;
    StandardErrorPath = log;
  };
}
