{ ... }:
# Darwin modules that are safe and wanted on EVERY host, including the
# MDM-managed work Mac.
#
# Deliberately NOT here:
#   ./firewall.nix   — application firewall / stealth mode / guest login are
#                      compliance controls. On a managed Mac these are enforced
#                      by config profile, and socketfilterfw failing against a
#                      locked setting aborts the whole activation. beast-only.
#   ./hostname.nix   — the MDM owns the machine name. beast-only.
#   ./dock.nix       — per-host app list, lives in hosts/<host>/.
#   ./homebrew.nix   — per-host cask list, lives in hosts/<host>/.
#   ./packages.nix   — per-host, lives in hosts/<host>/.
{
  imports = [
    ./nix.nix
    ./system.nix
    ./finder.nix
    ./keyboard.nix
    ./trackpad.nix
    ./preferences.nix
    ./screenshots.nix
    ./vorssaint.nix
    # Window manager: Spaceman, on trial. OmniWM + skhd and AeroSpace before
    # it are kept for rollback (see docs/rollback.md). Exactly one at a time.
    ./spaceman.nix
    # ./skhd.nix
    # ./aerospace.nix
    ./security.nix
    ./fonts.nix
    ./gc.nix
  ];
}
