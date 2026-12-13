{
  config,
  lib,
  pkgs,

  ...
}:
let
  cfg = config.gregnix.programs.graphical.apps.jellyfin-desktop;
in
{
  options.gregnix.programs.graphical.apps.jellyfin-desktop = {
    enable = lib.mkEnableOption "Jellyfin Desktop client";
  };

  config = lib.mkIf cfg.enable {
    home.packages = [ pkgs.jellyfin-desktop ];
  };
}
