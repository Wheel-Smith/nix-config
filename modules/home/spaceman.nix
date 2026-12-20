{ lib, pkgs, isWork, ... }:
# Spaceman (anomalyco/spaceman), on trial as OmniWM's successor. OmniWM and
# skhd are kept, commented out, so going back is two lines (docs/rollback.md).
# The app comes from the `anomaly-spaceman` cask (modules/darwin/spaceman.nix)
# and updates itself; only its config lives here.
#
# Only the behaviour actually used was carried over from OmniWM. Most of it is
# Spaceman's built-in shortcuts, so it is not repeated below:
#   Option+1..9 / Option+Shift+1..9  switch / send window (Option+0 = 10)
#   Option+<letter> / +Shift         letter workspaces, no skhd needed
#   Option+H/J/K/L                   focus, crossing monitors at the edges
#   Option+Shift+H/J/K/L             swap with the neighbour (or nest when
#                                    moving across a split), crossing monitors
#   Option+Minus / Option+Equal      shrink / grow the focused tile
#   Option+Tab                       previous workspace
#   Option+Shift+Tab                 move the whole workspace to the next
#                                    display; again to bring it back (with two
#                                    displays; with three it cycles)
#   Option+Shift+Space               float / tile
#   Option+/                         flip the workspace's root split axis
# Dropped on purpose: the Niri layout and tabbed columns, preselect,
# per-split toggle/swap, move-window-to-monitor chords (Option+Shift+H/J/K/L
# crosses monitors instead), OmniWM's bar, palette and quick terminal.
#
# Why the config is COPIED, not symlinked: Option+Shift+Tab saves the
# workspace's new display into config.toml before it moves anything, and gives
# up if the save fails, so a read-only store symlink would break it. Every
# switch overwrites the copy, so a move lasts until the next `just switch`,
# when the displays below win again. Edits made in Spaceman's Settings window
# are likewise temporary: make them here.
let
  # Shared with OmniWM's module: the letters and the apps routed to them.
  # Spaceman only reads `letter` and `apps`; the numbers are OmniWM's.
  letterWorkspaces = import ../shared/letter-workspaces.nix { inherit lib isWork; };

  route = workspace: bundle_id: {
    inherit bundle_id workspace;
    action = "route";
    # Every new window of the app, as OmniWM did, not only its first one.
    windows = "all";
  };
  float = bundle_id: { inherit bundle_id; action = "float"; };

  # Small utility windows float instead of being squeezed into a tile. A rule
  # for an app that is not installed is a no-op, so this is shared.
  # (System Settings and Calculator already float by default.)
  floatRules = map float [
    "me.proton.pass.electron"
    "ch.protonvpn.mac"
    "org.eduvpn.app"
    "io.tailscale.ipn.macsys"
    "com.vorssaint.utils" # Vorssaint, including its settings window
  ];

  sharedRoutes = [
    (route 1 "com.brave.Browser")
    (route 2 "md.obsidian")
    (route 3 "com.mitchellh.ghostty")
  ];

  # Routing an app to a letter is what enables that letter's Option+<letter>
  # chords. A brand-new letter registers its chords on Spaceman's next start.
  letterRoutes = lib.concatMap (ws: map (route ws.letter) ws.apps) letterWorkspaces;

  personalRoutes = [
    (route 4 "com.apple.MobileSMS")
    (route 4 "net.whatsapp.WhatsApp")
    (route 5 "ch.protonmail.desktop")
  ];

  # MDM-deployed apps. The old Teams bundle id is kept so the rule survives
  # either build. Outlook shares S with Slack: mail and chat side by side.
  workRoutes = [
    (route 4 "com.microsoft.teams2")
    (route 4 "com.microsoft.teams")
    (route "S" "com.microsoft.Outlook")
  ];

  # Displays by name, not "main"/"secondary": "main" is whichever display
  # macOS gives the menu bar, which flips between the two Dells after a lock
  # or display sleep. Main is the vertical U2422HE, secondary the horizontal
  # U2422H (the names `spaceman displays` prints). A display that is not
  # connected falls back to the menu-bar display, so the laptop on its own, or
  # a Mac without these monitors, simply gets everything. Names, not UUIDs,
  # so no hardware identifier lands in this public repo.
  mainDisplay = "DELL U2422HE";
  secondaryDisplay = "DELL U2422H";
  # The browser's workspace lives on the horizontal monitor; everything else
  # on the vertical one. Without this, Spaceman would put 6-10 on secondary.
  workspaces =
    map (n: { workspace = n; monitor = if n == 1 then secondaryDisplay else mainDisplay; }) (lib.range 1 10)
    ++ map (ws: { workspace = ws.letter; monitor = mainDisplay; }) letterWorkspaces;

  settings = {
    version = 1;

    settings = {
      layout = "dwindle";
      # No Workspace HUD capsule popping up on every workspace switch; the
      # menu-bar icon already names the active workspace.
      hud = false;
      # Option+H/J/K/L and the other keyboard moves bring the pointer along.
      mouse_follows_focus = "window";
      gaps =
        if isWork
        then { inner = 10; outer = 8; }
        else { inner = 5; outer = 5; };
    };

    shortcuts.bindings = {
      # Fills the display with the focused tile (Spaceman's Fullscreen
      # Layout: every tile of the workspace stacks full size, focused one on
      # top, Option+H/J/K/L steps through them). Not native fullscreen. The
      # built-in Option+Shift+F does the same and stays.
      "alt+f" = "fullscreen";
    };

    # Experimental in Spaceman, but both were on under OmniWM.
    labs = {
      # Focus the tile the pointer rests on (~150 ms), without a click.
      focus_follows_mouse = true;
      # Highlight ring around the focused window. Its colour is fixed: the
      # orange OmniWM border has no equivalent.
      focus_border = true;
    };

    # First match wins, so floats go before routes.
    rules =
      floatRules
      ++ sharedRoutes
      ++ letterRoutes
      ++ (if isWork then workRoutes else personalRoutes);

    inherit workspaces;
  };

  configFile = (pkgs.formats.toml { }).generate "spaceman-config.toml" settings;
in
{
  home.activation.spacemanConfig = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    spaceman_dir="$HOME/Library/Application Support/Spaceman"
    spaceman_cli=/opt/homebrew/bin/spaceman
    if cmp -s ${configFile} "$spaceman_dir/config.toml"; then
      :
    # Spaceman throws away an invalid file and runs on defaults, so check it
    # with Spaceman's own parser first and keep the old file if it fails.
    elif [ -x "$spaceman_cli" ] && ! "$spaceman_cli" config-check ${configFile} >/dev/null; then
      warnEcho "spaceman: generated config rejected, keeping the current one:"
      "$spaceman_cli" config-check ${configFile} || true
    else
      run mkdir -p "$spaceman_dir"
      # Written beside the target, then renamed over it, so Spaceman's live
      # reload never sees a half-written file.
      run install -m 0644 ${configFile} "$spaceman_dir/.config.toml.nix"
      run mv -f "$spaceman_dir/.config.toml.nix" "$spaceman_dir/config.toml"
    fi
  '';
}
