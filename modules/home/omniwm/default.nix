{ lib, pkgs, isWork, ... }:
# OmniWM, the successor to modules/darwin/aerospace.nix (kept, commented out of
# modules/darwin/default.nix, so rolling back is one line).
#
# Why this is shaped the way it is: OmniWM REJECTS a partial settings.toml.
# Every section, every key and every hotkey action id must be present, and a
# rejected file silently falls back to built-in defaults. So instead of
# hand-writing the whole schema, we vendor the canonical defaults that OmniWM
# itself writes on first launch (defaults-<version>.toml, captured with
# `just omniwm-capture`) and layer our overrides on top. Overrides are checked
# against that file at eval time, so a typo or a key removed upstream fails
# the build instead of producing a file OmniWM throws away.
#
# Bootstrap / version bump: when there is no defaults file for the running
# OmniWM version, no settings.toml is written at all. OmniWM then writes its
# own defaults on launch; run `just omniwm-capture` and switch again. The
# version only changes when overlays/default.nix is edited, never on a plain
# `nix flake update`, so this state is always one you asked for.
let
  omniwm = pkgs.omniwm;
  defaultsFile = ./defaults-${omniwm.version}.toml;
  haveDefaults = builtins.pathExists defaultsFile;
  defaults = lib.importTOML defaultsFile;

  # Letter workspaces (C, S, M, ...) are defined in
  # modules/shared/letter-workspaces.nix, shared with modules/darwin/skhd.nix:
  # OmniWM's own hotkeys stop at nine workspaces, so skhd binds the letters and
  # OmniWM only has to create the workspaces and route apps to them.
  letterWorkspaces = import ../../shared/letter-workspaces.nix { inherit lib isWork; };
  skhdChords = lib.concatMap (ws: [ ws.omniwm.switch ws.omniwm.move ]) letterWorkspaces;

  # OmniWM stores workspaces by UUID. Derive stable ones from the letter so a
  # switch never churns them.
  uuidFor = seed:
    let h = lib.toUpper (builtins.hashString "sha256" "omniwm-workspace-${seed}"); in
    "${lib.substring 0 8 h}-${lib.substring 8 4 h}-${lib.substring 12 4 h}-${lib.substring 16 4 h}-${lib.substring 20 12 h}";

  rule = bundleId: workspace: { inherit bundleId; assignToWorkspace = workspace; };

  sharedWindowRules = [
    (rule "com.brave.Browser" "1")
    (rule "md.obsidian" "2")
    (rule "com.mitchellh.ghostty" "3")
  ];

  # Little Snitch (7 beta) needs no rule and cannot get one: its processes do
  # not list their windows over Accessibility, so OmniWM sees the window appear
  # (CGS) but finds no AX window to manage and gives up (trace:
  # `admission_rejected ... reason=retry_exhausted` after `ax_window_missing`).
  # Its windows are left floating, untouched. A `layout = "tile"` rule changes
  # nothing; only Little Snitch itself can fix it.

  # Small utility windows float instead of being squeezed into a tile. A rule
  # for an app that is not installed is a no-op, so this is shared.
  floatWindowRules = map (bundleId: { inherit bundleId; layout = "float"; }) [
    "com.apple.systempreferences" # System Settings
    "com.apple.calculator"
    "me.proton.pass.electron"
    "ch.protonvpn.mac"
    "org.eduvpn.app"
    "io.tailscale.ipn.macsys"
    "com.vorssaint.utils" # Vorssaint, including its settings window
  ];

  letterWindowRules = lib.concatMap (ws:
    map (app: rule app (toString ws.number)) ws.apps) letterWorkspaces;

  personalWindowRules = [
    (rule "com.apple.MobileSMS" "4")
    (rule "net.whatsapp.WhatsApp" "4")
    (rule "ch.protonmail.desktop" "5")
  ];

  # Both corporate apps are MDM-deployed, not in our Homebrew list. The old
  # Teams bundle id is kept so the rule survives either build. Outlook shares
  # the S workspace with Slack, so mail and chat sit side by side.
  slackWorkspace = toString (lib.findFirst (ws: ws.letter == "S") (throw "omniwm: no S letter workspace") letterWorkspaces).number;
  workWindowRules = [
    (rule "com.microsoft.teams2" "4")
    (rule "com.microsoft.teams" "4")
    (rule "com.microsoft.Outlook" slackWorkspace)
  ];

  # Action id -> chord. Anything not listed keeps OmniWM's default binding,
  # unless its default chord is claimed here, in which case it is unassigned.
  # Some of these equal today's defaults; they are listed anyway so a
  # re-captured defaults file from a newer OmniWM cannot move keys we rely on.
  hotkeys = {
    "focus.left" = "Option+H";
    "focus.down" = "Option+J";
    "focus.up" = "Option+K";
    "focus.right" = "Option+L";

    "move.left" = "Option+Shift+H";
    "move.down" = "Option+Shift+J";
    "move.up" = "Option+Shift+K";
    "move.right" = "Option+Shift+L";

    # Closest analogues of AeroSpace's `layout tiles` / `layout accordion`.
    "toggleWorkspaceLayout" = "Option+Slash";
    "toggleColumnTabbed" = "Option+Comma";
    "toggleFocusedWindowFloating" = "Option+Shift+Space";
    # Fills the workspace; does not create a native macOS fullscreen Space.
    "toggleFullscreen" = "Option+F";

    "resizeFocusedWindow.shrink" = "Option+Minus";
    "resizeFocusedWindow.grow" = "Option+Equal";

    # Its default Option+Shift+O belongs to the O workspace now (skhd).
    "toggleOverview" = "Option+Shift+W";

    # Send the focused window to the monitor in that direction (all four,
    # so it works however the displays are arranged).
    "moveWindowToMonitor.left" = "Control+Option+Shift+H";
    "moveWindowToMonitor.down" = "Control+Option+Shift+J";
    "moveWindowToMonitor.up" = "Control+Option+Shift+K";
    "moveWindowToMonitor.right" = "Control+Option+Shift+L";

    "workspaceBackAndForth" = "Option+Tab";
    # Option+Shift+Tab is an skhd toggle (modules/darwin/skhd.nix) that sends
    # the workspace to whichever monitor is the other one.
    "moveWorkspaceToMonitor.right" = "Unassigned";

    # Dwindle. Every tile is a split of its parent, horizontal or vertical.
    # toggleSplit flips the direction of the focused window's split, swapSplit
    # exchanges the two halves. Preselect chooses the side of the focused
    # window where the NEXT window opens (or lands when moved), instead of
    # Dwindle's automatic longest-side choice. Escape cancels it.
    "toggleSplit" = "Option+E";
    "swapSplit" = "Option+Shift+E";
    "preselect.left" = "Control+Option+H";
    "preselect.down" = "Control+Option+J";
    "preselect.up" = "Control+Option+K";
    "preselect.right" = "Control+Option+L";
    "preselectClear" = "Control+Option+Escape";

    # Vicinae is the launcher. The palette's default Control+Option+Space also
    # steals macOS's "select next input source" shortcut.
    "openCommandPalette" = "Unassigned";
    "openMenuAnywhere" = "Unassigned";
  }
  // lib.listToAttrs (lib.concatMap (i: [
    (lib.nameValuePair "switchWorkspace.${toString i}" "Option+${toString (i + 1)}")
    (lib.nameValuePair "moveToWorkspace.${toString i}" "Option+Shift+${toString (i + 1)}")
  ]) (lib.range 0 8));

  orange = { red = 1.0; green = 0.584; blue = 0.0; alpha = 1.0; };

  overrides = {
    general = {
      # Hyprland-style BSP everywhere; Option+/ flips a workspace to Niri.
      defaultLayoutType = "dwindle";
      # Nix owns upgrades (overlays/default.nix); the in-app updater would
      # only nag about a version the store path can never become.
      updateChecksEnabled = false;
      # `omniwmctl` needs this. Local socket only; AeroSpace's CLI was always on.
      ipcEnabled = true;
      # Windows snap into place instead of sliding.
      animationsEnabled = false;
    };

    gaps = {
      # Work: 10 px between tiles, 8 px at the screen edges.
      size = if isWork then 10.0 else 5.0;
      # Layout fullscreen (Option+F) keeps the outer margins too.
      fullscreenUsesOuterGaps = true;
      outer =
        let edge = if isWork then 8.0 else 5.0;
        in { left = edge; right = edge; top = edge; bottom = edge; };
    };

    # Built in, replacing JankyBorders. Orange matches the macOS accent set in
    # preferences.nix (0xffff9500).
    borders = { enabled = true; width = 2.0; color = orange; darkColor = orange; };

    focus = {
      followsMouse = true;
      moveMouseToFocusedWindow = true;
      # Like AeroSpace: at a screen edge, Option+hjkl focuses and
      # Option+Shift+hjkl moves onto the neighbouring monitor, and focus
      # follows a window sent to another monitor.
      crossesMonitorAtEdge = true;
      moveCrossesMonitorAtEdge = true;
      followsWindowToMonitor = true;
    };

    # OmniWM's drag-to-swap gesture defaults to Option+drag, which also grabs
    # macOS's own Option+drag on a window edge (resize from the centre, all
    # sides at once). Move the gesture to Option+Command so plain Option-drag
    # resizing works again. Option+right-drag (resize a tiled window) is a
    # different button and stays.
    gestures.mouseMoveModifierKey = "optionCommand";

    # Off: while Hidden Bar conceals icons, OmniWM 0.7.3 hides its own
    # menu-bar item too (HiddenBarStatusItems.swift) and shows a stand-in
    # under the notch instead, which loses the workspace name below. Unused
    # menu-bar icons are switched off in System Settings → Menu Bar instead.
    hiddenBar.enabled = false;

    # On a notched display the bar is pushed below the menu bar, where it
    # floats over the top of the focused window. Keep it out of the way:
    # hidden until Control+Command is held (Option would collide with every
    # Option+ hotkey), with the active workspace always named in OmniWM's
    # menu-bar icon instead.
    workspaceBar = {
      revealModifier = "controlCommand";
      hideEmptyWorkspaces = true;
      deduplicateAppIcons = true;
      accentColor = orange;
      inactiveIconOpacity = 0.5;
    };
    statusBar.showWorkspaceName = true;

    # Monitor roles. Without a ranking, OmniWM's Main/Secondary follow whichever
    # display macOS currently gives the menu bar, and with two external monitors
    # that flips after a screen lock or display sleep: every workspace homed on
    # Main/Secondary then swaps monitors and windows (Outlook, the private Brave
    # window) land on the wrong screen. Ranking the two by name makes the roles
    # independent of macOS: Main is the vertical DELL U2422HE, Secondary the
    # horizontal DELL U2422H. Names are used (not display UUIDs) so no
    # hardware identifier lands in this public repo; they are unique today, so if
    # a second identical model ever joins, record its displayUUID here.
    monitors.ranking = [
      { name = "DELL U2422HE"; }
      { name = "DELL U2422H"; }
    ];
  };

  # Keys OmniWM accepts but leaves out of its defaults while unset (optional
  # in its schema). Add to this when setting another optional key.
  optionalKeys = [
    "monitors"
    "borders.darkColor" "workspaceBar.inactiveIconOpacity" "workspaceBar.accentColor"
  ];

  # Every override path must already exist in OmniWM's own defaults.
  checkKeys = path: base: over:
    lib.mapAttrs (name: value:
      let where = lib.concatStringsSep "." (path ++ [ name ]); in
      if !(base ? ${name}) && lib.elem where optionalKeys then
        value
      else if !(base ? ${name}) then
        throw "omniwm: `${where}` is not a key in ${baseNameOf defaultsFile}"
      else if lib.isAttrs value && lib.isAttrs base.${name} then
        checkKeys (path ++ [ name ]) base.${name} value
      else
        value) over;

  knownHotkeyIds = map (h: h.id) defaults.hotkeys;
  # skhd sees keys before OmniWM does, so an OmniWM binding on a letter chord
  # would silently never fire. Defaults there are unassigned; our own
  # bindings there are an error.
  claimedChords = lib.remove "Unassigned" (lib.attrValues hotkeys) ++ skhdChords;

  mergedHotkeys =
    assert lib.all (id:
      if !(lib.elem id knownHotkeyIds) then
        throw "omniwm: hotkey action `${id}` does not exist in OmniWM ${omniwm.version}"
      else if lib.elem hotkeys.${id} skhdChords then
        throw "omniwm: `${id}` is bound to ${hotkeys.${id}}, which skhd owns for a letter workspace"
      else true
    ) (lib.attrNames hotkeys);
    map (h:
      if hotkeys ? ${h.id} then h // { binding = hotkeys.${h.id}; }
      else if lib.elem (h.binding or "") claimedChords then h // { binding = "Unassigned"; }
      else h) defaults.hotkeys;

  # Upstream pins 6 and 7 to a secondary monitor with emoji labels. Instead,
  # every workspace follows defaultLayoutType and lives on the main display,
  # except the browser's, which lives on the external monitor. OmniWM has no
  # unpinned workspaces, and a window can only be sent to a monitor that is
  # showing one, so without it the external monitor could receive nothing.
  # With the external monitor unplugged it falls back to the main display.
  # Letter workspaces are appended as 10, 11, ...
  onMainFollowingDefaultLayout = {
    layoutType = "default";
    monitorAssignment = { type = "main"; };
  };
  onSecondary = ws:
    if ws.name == "1" then ws // { monitorAssignment = { type = "secondary"; }; } else ws;
  mergedWorkspaces =
    map (ws: onSecondary (removeAttrs ws [ "displayName" ] // onMainFollowingDefaultLayout)) defaults.workspaces
    ++ map (ws: onMainFollowingDefaultLayout // {
      id = uuidFor ws.letter;
      name = toString ws.number;
      displayName = ws.letter;
    }) letterWorkspaces;

  # Upstream's defaults carry compatibility rules (minimum sizes for apps
  # that misbehave when tiled small). OmniWM applies only the FIRST rule for a
  # bundle id, so a second rule of ours for the same app (Spotify, Ghostty,
  # Messages, Discord, Outlook) was silently ignored. Merge ours into the
  # upstream rule instead (keeping its id and sizes), and append the rest.
  ourAppRules =
    floatWindowRules
    ++ sharedWindowRules
    ++ letterWindowRules
    ++ (if isWork then workWindowRules else personalWindowRules);
  hasUpstreamRule = r: lib.any (d: d.bundleId == r.bundleId) defaults.appRules;
  mergedAppRules =
    map (d: lib.foldl' (acc: r: if r.bundleId == d.bundleId then acc // r else acc) d ourAppRules) defaults.appRules
    ++ lib.filter (r: !hasUpstreamRule r) ourAppRules;

  settings =
    lib.recursiveUpdate defaults (checkKeys [ ] defaults overrides)
    // {
      hotkeys = mergedHotkeys;
      workspaces = mergedWorkspaces;
      appRules = mergedAppRules;
    };
in
{
  warnings = lib.optional (!haveDefaults) ''
    omniwm: no ${baseNameOf defaultsFile} captured yet, so no settings.toml is
    written and OmniWM runs on its built-in defaults. Launch it once, then run
    `just omniwm-capture` and switch again to apply this repo's config.
  '';

  programs.omniwm = {
    enable = true;
    package = omniwm;
    settings = if haveDefaults then settings else { };
  };
}
