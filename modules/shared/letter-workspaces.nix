{ lib, isWork }:
# Letter workspaces for modules/home/spaceman.nix: each letter's apps are
# routed to it, and routing an app to a letter is what gives that letter its
# Option+<letter> / Option+Shift+<letter> chords in Spaceman.
#
# A plain function returning data (not a module), so any module can import it.
let
  letters = [
    { letter = "C"; apps = [ "com.anthropic.claudefordesktop" "com.microsoft.VSCode" "org.jkiss.dbeaver.core.product" ]; }
    { letter = "D"; apps = [ "com.hnc.Discord" "app.legcord.Legcord" ]; }
    # Slack is a cask on beast but admin-deployed on work, so it is installed on
    # both even though only one host's homebrew list mentions it.
    { letter = "S"; apps = [ "com.tinyspeck.slackmacgap" ]; }
    { letter = "M"; apps = [ "com.spotify.client" ]; }
    { letter = "R"; apps = [ "com.apple.reminders" ]; }
    { letter = "T"; apps = lib.optionals (!isWork) [ "ru.keepcoder.Telegram" ]; }
  ];
in
# A letter with no apps on this host (Telegram on work) is dropped, so its key
# keeps typing its character instead of opening an empty workspace.
lib.filter (ws: ws.apps != [ ]) letters
