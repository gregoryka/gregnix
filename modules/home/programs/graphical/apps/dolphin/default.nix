{
  config,
  lib,
  pkgs,

  ...
}:
let
  cfg = config.gregnix.programs.graphical.apps.dolphin;
in
{
  options.gregnix.programs.graphical.apps.dolphin = {
    enable = lib.mkEnableOption "Dolphin file manager";
  };

  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion = pkgs.stdenv.hostPlatform.isLinux;
        message = "gregnix.programs.graphical.apps.dolphin is only supported on Linux.";
      }
    ];

    home.packages = with pkgs.kdePackages; [
      dolphin
      kio-extras
      kservice
    ];

    # Fix Dolphin's "Open With" menu outside Plasma by providing
    # plasma-applications.menu under $XDG_CONFIG_HOME/menus/.
    home.sessionVariables.XDG_MENU_PREFIX = "plasma-";
    systemd.user.sessionVariables.XDG_MENU_PREFIX = "plasma-";

    xdg = {
      configFile."menus/plasma-applications.menu".source =
        "${pkgs.kdePackages.plasma-workspace}/etc/xdg/menus/plasma-applications.menu";
      mimeApps = {
        enable = true;
        defaultApplications."inode/directory" = "org.kde.dolphin.desktop";
      };
    };
  };
}
