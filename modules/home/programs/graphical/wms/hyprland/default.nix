{
  config,
  lib,
  pkgs,
  osConfig ? { },

  ...
}:
let
  inherit (lib) types mkIf;
  inherit (lib.gregnix) mkOpt;

  cfg = config.gregnix.programs.graphical.wms.hyprland;

  xkb = osConfig.services.xserver.xkb or { };
  hasNvidia = osConfig.gregnix.hardware.gpu.nvidia.enable or false;
  hasBluetooth = osConfig.hardware.bluetooth.enable or false;

  # Values only Nix knows, handed to hyprland.lua as `local nix = { ... }`.
  nixValues = {
    env =
      lib.optionalAttrs hasNvidia {
        GBM_BACKEND = "nvidia-drm";
        __GLX_VENDOR_LIBRARY_NAME = "nvidia";
        NVD_BACKEND = "direct";
      }
      // lib.optionalAttrs (cfg.drmDevices != [ ]) {
        AQ_DRM_DEVICES = lib.concatStringsSep ":" cfg.drmDevices;
      };
    inherit (cfg) monitors terminal;
    kb_layout = xkb.layout or "us";
    kb_options = xkb.options or "";
    screenshot = "${lib.getExe pkgs.grim} -g \"$(${lib.getExe pkgs.slurp})\" - | ${lib.getExe' pkgs.wl-clipboard "wl-copy"}";
  };
in
{
  options.gregnix.programs.graphical.wms.hyprland = with types; {
    enable = lib.mkEnableOption "Hyprland with a minimal desktop (bar, notifications, lock, idle)";
    monitors =
      mkOpt (listOf (attrsOf str))
        [
          {
            output = "";
            mode = "preferred";
            position = "auto";
            scale = "1";
          }
        ]
        ''
          `hl.monitor` rules (`output`, `mode`, `position`, `scale`, all
          strings). `output` is a connector (`DP-2`), `desc:<make> <model>
          <serial>`, or empty for any other monitor; `hyprctl monitors` shows
          both names.
        '';
    terminal = mkOpt str "ghostty" "Terminal started with Super+Return.";
    drmDevices = mkOpt (listOf str) [ ] ''
      GPUs for Hyprland (`AQ_DRM_DEVICES`), primary renderer first. Paths
      can't contain ":", so not /dev/dri/by-path; use udev symlinks.
    '';
  };

  config = mkIf cfg.enable {
    wayland.windowManager.hyprland = {
      enable = true;
      # The NixOS module installs Hyprland and its portal.
      package = null;
      portalPackage = null;

      # Hyprland 0.57+ only reads hyprland.lua; the config itself is plain Lua.
      extraConfig = ''
        local nix = ${lib.generators.toLua { } nixValues}
      ''
      + builtins.readFile ./hyprland.lua;
    };

    home.packages = [ pkgs.wl-clipboard ];

    home.pointerCursor = {
      enable = true;
      package = pkgs.adwaita-icon-theme;
      name = "Adwaita";
      size = 24;
      gtk.enable = true;
      hyprcursor.enable = true;
    };

    programs = {
      waybar = {
        enable = true;
        systemd.enable = true;
        settings.main = {
          layer = "top";
          position = "top";
          height = 28;
          modules-left = [ "hyprland/workspaces" ];
          modules-center = [ "clock" ];
          modules-right = [
            "hyprland/language"
            "pulseaudio"
            "network"
            "cpu"
            "memory"
            "tray"
          ];
          clock.format = "{:%a %d %b %H:%M}";
          "hyprland/language".format = "{short}";
          pulseaudio.on-click = lib.getExe pkgs.pavucontrol;
          network = {
            format-ethernet = "{ipaddr}";
            format-wifi = "{essid} {signalStrength}%";
            format-disconnected = "offline";
          };
          tray.spacing = 8;
        };
      };

      hyprlock = {
        enable = true;
        settings = {
          general.hide_cursor = true;
          background = [ { color = "rgb(1e1e2e)"; } ];
          input-field = [
            {
              monitor = "";
              size = "300, 50";
              placeholder_text = "Password";
            }
          ];
        };
      };
    };

    services = {
      mako = {
        enable = true;
        settings.default-timeout = 5000;
      };

      hypridle = {
        enable = true;
        settings = {
          general = {
            lock_cmd = "pidof hyprlock || hyprlock";
            before_sleep_cmd = "loginctl lock-session";
            # hyprctl dispatch takes a Lua dispatcher since 0.57.
            after_sleep_cmd = "hyprctl dispatch 'hl.dsp.dpms({ action = \"on\" })'";
          };
          listener = [
            {
              timeout = 600;
              on-timeout = "loginctl lock-session";
            }
            {
              timeout = 900;
              on-timeout = "hyprctl dispatch 'hl.dsp.dpms({ action = \"off\" })'";
              on-resume = "hyprctl dispatch 'hl.dsp.dpms({ action = \"on\" })'";
            }
          ];
        };
      };

      hyprpolkitagent.enable = true;
      network-manager-applet.enable = true;
      blueman-applet.enable = hasBluetooth;
    };
  };
}
