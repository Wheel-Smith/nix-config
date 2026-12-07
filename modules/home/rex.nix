{ pkgs, ... }:
# Rex terminal (https://www.superlogical.com/rex).
#
# The split between Nix and the app:
#   - Rex.app is installed by hand into /Applications. There is no Homebrew
#     cask and the flake has no app output; the app updates itself (Sparkle)
#     and runs this Mac's Rex server. The module refuses services.rex on macOS
#     for that reason.
#   - Nix provides the `rex` CLI on PATH everywhere (Ghostty, scripts, agents),
#     the xterm-rex terminfo in ~/.terminfo, and ~/.config/rex/init.lua.
#
# The app can update ahead of the version pinned in flake.lock. Inside a Rex
# pane, REX_BIN_DIR points at the CLI bundled with the running server, so the
# zsh snippet below puts that one first and the two always match there.
# `nix flake update rex` catches the pinned CLI up for everywhere else.
#
# The ssh guard (TERM=xterm-rex -> xterm-256color for hosts without the entry)
# can't go through programs.ssh here, because on beast secrets.nix renders
# ~/.ssh/config itself. secrets.nix adds the same two Includes instead.
{
  programs.rex = {
    enable = true;
    config = ./rex/init.lua;
    sshGuard = false;
  };

  # The docs' status helper as a command, for scripts that wrap long runs
  # (`just switch`, homelab's scripts/play). See rex/rex-status.sh.
  home.packages = [
    (pkgs.writeShellApplication {
      name = "rex-status";
      runtimeInputs = [ pkgs.coreutils ];
      text = builtins.readFile ./rex/rex-status.sh;
    })
  ];

  # Terminal font. Rex keeps it in its defaults domain (a family name, like
  # its own "SF Mono" default); the font itself comes from modules/darwin/fonts.nix.
  targets.darwin.defaults."com.superlogical.rex" = {
    "Workspace.terminalFontName" = "OpenMono Nerd";
  };

  programs.zsh.initContent = ''
    if [ -n "$REX_BIN_DIR" ]; then
      export PATH="$REX_BIN_DIR:$PATH"
    fi
  '';
}
