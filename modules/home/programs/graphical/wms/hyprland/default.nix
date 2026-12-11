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
  hasVicinae = config.gregnix.programs.graphical.apps.vicinae.enable;

  workspaces = lib.genList (i: toString (i + 1)) 9;
in
{
  options.gregnix.programs.graphical.wms.hyprland = with types; {
    enable = lib.mkEnableOption "Hyprland with a minimal desktop (bar, notifications, lock, idle)";
    monitors = mkOpt (listOf str) [ ", preferred, auto, 1" ] ''
      Hyprland `monitor` lines, by connector (`DP-2`) or by
      `desc:<make> <model> <serial>`; `hyprctl monitors` shows both.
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

      settings = {
        "$mod" = "SUPER";

        monitor = cfg.monitors;

        env =
          lib.optionals hasNvidia [
            "GBM_BACKEND,nvidia-drm"
            "__GLX_VENDOR_LIBRARY_NAME,nvidia"
            "NVD_BACKEND,direct"
          ]
          ++ lib.optional (cfg.drmDevices != [ ]) "AQ_DRM_DEVICES,${lib.concatStringsSep ":" cfg.drmDevices}";

        input = {
          kb_layout = xkb.layout or "us";
          kb_options = xkb.options or "";
          follow_mouse = 1;
        };

        general = {
          gaps_in = 4;
          gaps_out = 8;
          border_size = 2;
        };

        misc = {
          disable_hyprland_logo = true;
          disable_splash_rendering = true;
        };

        bind = [
          "$mod, Return, exec, ${cfg.terminal}"
          "$mod, Q, killactive,"
          "$mod SHIFT, E, exit,"
          "$mod, F, fullscreen,"
          "$mod, V, togglefloating,"
          "$mod, Escape, exec, loginctl lock-session"
          "$mod, left, movefocus, l"
          "$mod, right, movefocus, r"
          "$mod, up, movefocus, u"
          "$mod, down, movefocus, d"
          "$mod SHIFT, left, movewindow, l"
          "$mod SHIFT, right, movewindow, r"
          "$mod SHIFT, up, movewindow, u"
          "$mod SHIFT, down, movewindow, d"
          ", Print, exec, ${lib.getExe pkgs.grim} -g \"$(${lib.getExe pkgs.slurp})\" - | ${lib.getExe' pkgs.wl-clipboard "wl-copy"}"
        ]
        ++ lib.optional hasVicinae "$mod, D, exec, vicinae toggle"
        ++ lib.concatMap (ws: [
          "$mod, ${ws}, workspace, ${ws}"
          "$mod SHIFT, ${ws}, movetoworkspace, ${ws}"
        ]) workspaces;

        bindm = [
          "$mod, mouse:272, movewindow"
          "$mod, mouse:273, resizewindow"
        ];

        bindel = [
          ", XF86AudioRaiseVolume, exec, wpctl set-volume -l 1 @DEFAULT_AUDIO_SINK@ 5%+"
          ", XF86AudioLowerVolume, exec, wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-"
        ];
        bindl = [ ", XF86AudioMute, exec, wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle" ];
      };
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
            after_sleep_cmd = "hyprctl dispatch dpms on";
          };
          listener = [
            {
              timeout = 600;
              on-timeout = "loginctl lock-session";
            }
            {
              timeout = 900;
              on-timeout = "hyprctl dispatch dpms off";
              on-resume = "hyprctl dispatch dpms on";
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
