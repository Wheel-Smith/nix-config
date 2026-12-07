{ pkgs, ... }:
{
  fonts.packages = with pkgs; [
    (callPackage ../../pkgs/openmono.nix { })
    nerd-fonts.caskaydia-cove
    nerd-fonts.jetbrains-mono
    nerd-fonts.fira-code
    nerd-fonts.hack
  ];
}
