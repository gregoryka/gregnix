{
  config,
  lib,
  pkgs,

  ...
}:
let
  cfg = config.gregnix.programs.graphical.wms.hyprland;
in
{
  options.gregnix.programs.graphical.wms.hyprland = {
    enable = lib.mkEnableOption "Hyprland";
  };

  config = lib.mkIf cfg.enable {
    # Also sets up the Hyprland portal, polkit and the wayland session entry;
    # the compositor's own settings live in the Home Manager module.
    programs.hyprland.enable = true;

    # File chooser and other portals Hyprland's own portal doesn't provide.
    xdg.portal.extraPortals = [ pkgs.xdg-desktop-portal-gtk ];

    # Secret Service for the session, unlocked at login by pam_oo7.
    services.oo7.enable = true;

    # hyprlock authenticates through PAM.
    security.pam.services.hyprlock = { };

    gregnix.display-managers.tuigreet.enable = lib.mkDefault true;
  };
}
