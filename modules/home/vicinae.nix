{ config, lib, ... }:

# Vicinae's useful macOS features (launcher, clipboard history, emoji picker,
# calculator, and window switching) are enabled out of the box.  Keep the
# mutable settings file under Vicinae's control so its GUI can write settings,
# while providing a Nix-managed import for future defaults/customisation.
{
  home.file = {
    ".config/vicinae/nix-base.json".text = ''
      {
        // Nix-managed Vicinae defaults live here.
        // Add documented settings to this file as the setup is customised.
        "global_shortcuts": {
          // Vicinae calls the macOS Command modifier "control" here.
          "toggle": "control+space"
        }
      }
    '';
  };

  # Vicinae unpacks its extension runner into $TMPDIR/vicinae once, at launch.
  # macOS deletes $TMPDIR files left untouched for 3 days, so a long-running
  # Vicinae loses it and every Raycast extension (GIF Search...) then crashes
  # with "Cannot find module .../T/vicinae/extension-manager.js" until Vicinae
  # is restarted. Touch the files twice a day so they never look stale.
  launchd.agents.vicinae-tmp-keepalive = {
    enable = true;
    config = {
      ProgramArguments = [
        "/bin/sh"
        "-c"
        ''d="$(/usr/bin/getconf DARWIN_USER_TEMP_DIR)vicinae"; [ -d "$d" ] && /usr/bin/find "$d" -exec /usr/bin/touch {} +; exit 0''
      ];
      StartInterval = 43200;
      RunAtLoad = true;
    };
  };

  home.activation = {
    initialiseVicinaeSettings = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
      vicinae_dir="${config.home.homeDirectory}/.config/vicinae"
      vicinae_settings="$vicinae_dir/settings.json"
      mkdir -p "$vicinae_dir"

      # Do not overwrite settings made in Vicinae's GUI.  The import points at
      # the read-only Nix-managed file above; Vicinae's own settings remain
      # writable and survive future nix-darwin switches.
      if [ ! -e "$vicinae_settings" ] && [ ! -L "$vicinae_settings" ]; then
        printf '%s\n' '{"imports":["nix-base.json"]}' > "$vicinae_settings"
        chmod 600 "$vicinae_settings"
      fi
    '';
  };
}
