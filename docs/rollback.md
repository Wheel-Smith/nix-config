# Rollback

```bash
darwin-rebuild --list-generations
sudo darwin-rebuild rollback
```

If a Home Manager-managed file conflicts, check `*.backup` files.

## Window manager: back to AeroSpace

Spaceman (`modules/home/spaceman.nix`, `modules/darwin/spaceman.nix`) is the
window manager. AeroSpace is kept commented out; exactly one can be enabled.

1. Quit Spaceman (menu bar › Quit; it puts parked windows back first).
2. In `modules/darwin/default.nix`, comment out `./spaceman.nix` and uncomment
   `./aerospace.nix`. Removing the cask uninstalls Spaceman on the next switch.
3. `just switch`, then grant AeroSpace Accessibility.

AeroSpace binds its own letter workspaces; it does not read
`modules/shared/letter-workspaces.nix`.

## Window manager: OmniWM + skhd

OmniWM (with skhd for letter workspaces) came between AeroSpace and Spaceman
and was removed from the repo. To get it back, revert the commit that removed
it: `git log --oneline -- modules/darwin/skhd.nix` finds it.
