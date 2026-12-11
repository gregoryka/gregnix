{
  config,
  lib,

  ...
}:
let
  cfg = config.gregnix.programs.graphical.apps.steam;
in
{
  options.gregnix.programs.graphical.apps.steam = {
    enable = lib.mkEnableOption "Steam";
  };

  config = lib.mkIf cfg.enable {
    gregnix.hardware.opengl.enable = true;

    # Remote Play and local game transfers stay off: they need open ports.
    programs = {
      steam.enable = true;
      gamemode.enable = true;
    };

    gregnix.user.extraGroups = [ "gamemode" ];
  };
}
