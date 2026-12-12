{
  inputs,
  lib,
  pkgs,
  ...
}:
let
  inherit (inputs.lanzaboote.inputs) crane rust-overlay;
  lanzaboote = import inputs.lanzaboote {
    inherit pkgs rust-overlay;
    inherit (pkgs.stdenv.hostPlatform) system;
    crane = crane.mkLib pkgs;
  };
in
lanzaboote.packages.lzbt.overrideAttrs (old: {
  meta = old.meta // {
    description = "Lanzaboote tool that signs and installs NixOS boot files for Secure Boot";
    homepage = "https://github.com/nix-community/lanzaboote";
    license = lib.licenses.gpl3Only;
    platforms = lib.platforms.linux;
  };
})
