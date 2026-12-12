{ config, ... }:
{
  gregnix = {
    archetypes.personal.enable = true;
    suites.common.enable = true;

    nix.useLix = true;

    user = {
      enable = true;
      name = "gregory.kanter";
    };

    programs = {
      terminal = {
        emulators = {
          kitty.enable = true;
          ghostty.enable = true;
        };
        tools.antigravity-cli.enable = true;
      };

      graphical = {
        browsers.firefox.enable = true;

        apps = {
          antigravity-hub.enable = true;
          vicinae = {
            enable = true;
            settings.telemetry.system_info = false;
          };
        };

        wms.hyprland = {
          enable = true;
          # GTX 1080 renders; the iGPU drives nothing. Symlinks from the
          # host's udev rules.
          drmDevices = [
            "/dev/dri/dgpu"
            "/dev/dri/igpu"
          ];
          monitors = [
            {
              output = "DP-4";
              mode = "2560x1440@100";
              position = "0x0";
              scale = "1";
            }
            {
              output = "DP-2";
              mode = "2560x1440@100";
              position = "2560x0";
              scale = "1";
            }
            {
              output = "";
              mode = "preferred";
              position = "auto";
              scale = "1";
            }
          ];
        };
      };
    };
  };

  programs.git.settings.user.email =
    config.gregnix.programs.terminal.tools.git.identities.github-personal.email;

  home.file.Storage.source = config.lib.file.mkOutOfStoreSymlink "/data";

  home.stateVersion = "26.11";
}
