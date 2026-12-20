{ ... }:
# Spaceman, the window manager (config: modules/home/spaceman.nix).
#
# The cask is `anomaly-spaceman`; plain `spaceman` is an unrelated menu-bar
# Spaces app. Not an MDM-deployed app, so it is safe on the work Mac too
# (see the hard rule in hosts/work/homebrew.nix). It updates itself
# (`auto_updates`), so `brew upgrade` leaves it alone.
#
# Needs only Accessibility (no Input Monitoring, no Screen Recording, SIP on).
{
  homebrew.casks = [ "anomaly-spaceman" ];

  # Started at login from here, like hosts/beast/login-items.nix, so leave
  # Spaceman's own "Launch at Login" off. `open` does nothing if it is
  # already running. It also keeps at least one user agent declared, which
  # nix-darwin needs before it removes stale ones.
  launchd.user.agents.spaceman.serviceConfig = {
    ProgramArguments = [ "/usr/bin/open" "-a" "Spaceman" ];
    RunAtLoad = true;
  };
}
