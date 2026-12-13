{
  config,
  lib,
  pkgs,

  ...
}:
let
  cfg = config.gregnix.system.fonts;
in
{
  options.gregnix.system.fonts = {
    enable = lib.mkEnableOption "managing fonts";
  };

  config = lib.mkIf cfg.enable {
    fonts = {
      # DejaVu, Liberation, Noto Color Emoji and friends, so non-Latin text
      # (including Hebrew) and emoji have a fallback.
      enableDefaultPackages = true;
      # Same terminal font as the Mac ("MonaspiceNe Nerd Font").
      packages = [ pkgs.nerd-fonts.monaspace ];
    };
  };
}
