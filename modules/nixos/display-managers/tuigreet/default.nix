{
  config,
  lib,
  pkgs,

  ...
}:
let
  cfg = config.gregnix.display-managers.tuigreet;

  sessions = "${config.services.displayManager.sessionData.desktops}/share/wayland-sessions";
in
{
  options.gregnix.display-managers.tuigreet = {
    enable = lib.mkEnableOption "greetd with tuigreet";
  };

  config = lib.mkIf cfg.enable {
    services.greetd = {
      enable = true;
      useTextGreeter = true;
      settings.default_session.command = lib.concatStringsSep " " [
        (lib.getExe pkgs.tuigreet)
        "--time"
        "--remember"
        "--remember-session"
        "--asterisks"
        "--sessions ${sessions}"
      ];
    };

    # Unlocks the oo7 keyring with the login password, as services.oo7 does
    # for the console login.
    security.pam.services.greetd.oo7.enable = config.services.oo7.enable;
  };
}
