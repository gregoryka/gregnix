{
  config,
  inputs,
  lib,
  osConfig ? { },
  pkgs,
  ...
}:
{
  imports = [ (lib.getFile "modules/common/nix/default.nix") ];

  # Under nix-darwin or NixOS the system nix.conf already has these settings;
  # standalone Home Manager writes them to the user's nix.conf instead.
  gregnix.nix = {
    enable = lib.mkDefault (!(osConfig ? nix));
    # So home modules see the system's choice even while this one is off.
    useLix = lib.mkDefault (osConfig.gregnix.nix.useLix or false);
  };

  nix = lib.mkIf config.gregnix.nix.enable {
    registry.nixpkgs.flake = inputs.nixpkgs;
    nixPath = [ "nixpkgs=flake:nixpkgs" ];
  };

  xdg.configFile."nixpkgs/config.nix".text = lib.generators.toPretty { } {
    inherit (pkgs.config) allowUnfree;
  };
}
