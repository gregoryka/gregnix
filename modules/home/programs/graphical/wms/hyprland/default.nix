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
  hasBluetooth = osConfig.hardware.bluetooth.enable or false;
  withUWSM = osConfig.programs.hyprland.withUWSM or false;
  hyprlandPkg = osConfig.programs.hyprland.package or pkgs.hyprland;

  qtEnv = {
    QT_QPA_PLATFORM = "wayland;xcb";
    QT_WAYLAND_DISABLE_WINDOWDECORATION = "1";
  };

  kdeglobalsFile = pkgs.runCommand "kdeglobals" { } ''
    cat ${pkgs.kdePackages.breeze}/share/color-schemes/BreezeDark.colors > "$out"
    cat >> "$out" <<'EOF'

    [Icons]
    Theme=breeze-dark

    [KDE]
    widgetStyle=Breeze
    LookAndFeelPackage=org.kde.breezedark.desktop
    EOF
  '';

  # Values only Nix knows, handed to hyprland.lua as `local nix = { ... }`.
  nixValues = {
    env = lib.optionalAttrs (cfg.drmDevices != [ ]) {
      AQ_DRM_DEVICES = lib.concatStringsSep ":" cfg.drmDevices;
    };
    inherit (cfg) monitors terminal;
    fallback_terminal = cfg.fallbackTerminal;
    with_uwsm = withUWSM;
    launcher =
      if config.programs.vicinae.enable then
        "${lib.getExe config.programs.vicinae.package} toggle"
      else
        lib.getExe pkgs.fuzzel;
    fallback_launcher = lib.getExe pkgs.fuzzel;
    screenshot = "${lib.getExe pkgs.hyprshot} -m region --raw | ${lib.getExe pkgs.satty} --filename -";
    screenshot_full = "${lib.getExe pkgs.hyprshot} -m output -m active -o ${config.home.homeDirectory}/Pictures/Screenshots";
    playerctl = lib.getExe pkgs.playerctl;
    kb_layout = xkb.layout or "us";
    kb_options = xkb.options or "";
  }
  // lib.optionalAttrs (cfg.fileManager != null) {
    file_manager = cfg.fileManager;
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
    terminal = mkOpt str "kitty" "Terminal started with Super+Return.";
    fallbackTerminal = mkOpt str "zellij terminal" "Fallback terminal started with Super+Shift+Return.";
    fileManager = mkOpt (nullOr str) null "File manager started with Super+E (null disables the bind).";
    wallpaper =
      mkOpt (nullOr path) null
        "Optional wallpaper image path for hyprpaper (null keeps Hyprland's default wallpaper).";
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
      # Avoid conflicting with UWSM's systemd graphical session management.
      systemd.enable = !withUWSM;

      # Hyprland 0.57+ only reads hyprland.lua; the config itself is plain Lua.
      extraConfig = ''
        local nix = ${lib.generators.toLua { } nixValues}
      ''
      + builtins.readFile ./hyprland.lua;
    };

    home.packages = [
      pkgs.wl-clipboard
      pkgs.playerctl
      pkgs.hyprshot
      pkgs.lxqt.pavucontrol-qt
      pkgs.kdePackages.breeze-icons
      pkgs.kdePackages.qqc2-desktop-style
    ]
    ++ lib.optional hasBluetooth pkgs.bluetui;

    home.pointerCursor = {
      enable = true;
      package = pkgs.kdePackages.breeze;
      name = "breeze_cursors";
      size = 24;
      hyprcursor.enable = true;
    };

    home.sessionVariables = qtEnv;
    systemd.user = {
      sessionVariables = qtEnv;
      tmpfiles.rules = [ "d %h/Pictures/Screenshots 0755 - - -" ];
    };

    qt = {
      enable = true;
      platformTheme.name = "kde";
      style.name = "breeze";
    };

    xdg.configFile."kdeglobals".source = kdeglobalsFile;

    # Keep unavoidable GTK/Electron apps dark with middle-click primary paste.
    dconf.settings."org/gnome/desktop/interface" = {
      color-scheme = "prefer-dark";
      gtk-enable-primary-paste = true;
    };

    programs = {
      satty = {
        enable = true;
        settings.general = {
          copy-command = "wl-copy";
          output-filename = "${config.home.homeDirectory}/Pictures/Screenshots/screenshot-%Y%m%d-%H%M%S.png";
        };
      };

      fuzzel = {
        enable = true;
        settings = {
          main = {
            font = "Sans Serif:size=11";
            dpi-aware = "auto";
            prompt = "❯ ";
            icon-theme = "breeze-dark";
            icons-enabled = true;
            lines = 10;
            width = 40;
            horizontal-pad = 16;
            vertical-pad = 12;
            inner-pad = 8;
          };
          colors = {
            background = "232629ff";
            text = "fcfcfcff";
            match = "3daee9ff";
            selection = "31363bff";
            selection-text = "fcfcfcff";
            border = "3daee9ff";
          };
          border = {
            width = 2;
            radius = 6;
          };
        };
      };

      waybar = {
        enable = true;
        systemd.enable = true;
        settings.main = {
          layer = "top";
          position = "top";
          height = 28;
          modules-left = [
            "hyprland/workspaces"
            "wlr/taskbar"
            "hyprland/window"
          ];
          modules-center = [
            "clock"
            "mpris"
          ];
          modules-right = [
            "idle_inhibitor"
            "hyprland/language"
            "pulseaudio"
          ]
          ++ lib.optional hasBluetooth "bluetooth"
          ++ [
            "network"
            "cpu"
            "memory"
            "tray"
          ];
          "wlr/taskbar" = {
            format = "{icon}";
            icon-size = 16;
            tooltip-format = "{title}";
            on-click = "activate";
            on-click-middle = "close";
          };
          "hyprland/window" = {
            max-length = 40;
            separate-outputs = true;
          };
          clock.format = "{:%a %d %b %H:%M}";
          mpris = {
            format = "{player_icon} {dynamic}";
            format-paused = "{status_icon} <i>{dynamic}</i>";
            dynamic-len = 30;
            player-icons.default = "▶";
            status-icons.paused = "⏸";
          };
          idle_inhibitor = {
            format = "{icon}";
            format-icons = {
              activated = "";
              deactivated = "";
            };
          };
          "hyprland/language".format = "{short}";
          pulseaudio.on-click = lib.getExe pkgs.lxqt.pavucontrol-qt;
          network = {
            format-ethernet = "{ipaddr}";
            format-wifi = "{essid} {signalStrength}%";
            format-disconnected = "offline";
            on-click = "${lib.getExe pkgs.kitty} --class floating-tui ${lib.getExe' pkgs.networkmanager "nmtui"}";
          };
          tray.spacing = 8;
        }
        // lib.optionalAttrs hasBluetooth {
          bluetooth = {
            format = " {status}";
            format-connected = " {device_alias}";
            format-connected-battery = " {device_alias} {device_battery_percentage}%";
            on-click = "${lib.getExe pkgs.kitty} --class floating-tui ${lib.getExe pkgs.bluetui}";
          };
        };
        style = ''
          * {
            font-family: sans-serif;
            font-size: 13px;
            border: none;
            border-radius: 0;
            min-height: 0;
          }

          window#waybar {
            background-color: #232629;
            color: #eff0f1;
            border-bottom: 1px solid #31363b;
          }

          #workspaces button {
            padding: 0 8px;
            color: #bdc3c7;
            background: transparent;
          }

          #workspaces button:hover {
            background: #31363b;
            color: #eff0f1;
          }

          #workspaces button.active {
            background: #31363b;
            color: #eff0f1;
            border-bottom: 2px solid #3daee9;
          }

          #workspaces button.urgent {
            background: #da4453;
            color: #eff0f1;
          }

          #taskbar button {
            padding: 0 6px;
            background: transparent;
          }

          #taskbar button:hover {
            background: #31363b;
          }

          #taskbar button.active {
            background: #31363b;
            border-bottom: 2px solid #3daee9;
          }

          #window,
          #clock,
          #mpris,
          #idle_inhibitor,
          #language,
          #pulseaudio,
          #bluetooth,
          #network,
          #cpu,
          #memory,
          #tray {
            padding: 0 8px;
          }

          #idle_inhibitor.activated {
            color: #3daee9;
          }

          #pulseaudio.muted,
          #network.disconnected {
            color: #da4453;
          }
        '';
      };

      hyprlock = {
        enable = true;
        settings = {
          general.hide_cursor = true;
          background = [
            (
              {
                path =
                  if cfg.wallpaper != null then toString cfg.wallpaper else "${hyprlandPkg}/share/hypr/wall0.png";
                blur_passes = 3;
                blur_size = 6;
                color = "rgb(27, 30, 32)";
              }
              // lib.optionalAttrs (cfg.wallpaper == null) {
                reload_time = 60;
                reload_cmd = "${lib.getExe' pkgs.coreutils "shuf"} -e -n 1 ${hyprlandPkg}/share/hypr/wall*.png";
                crossfade_time = 1.0;
              }
            )
          ];
          input-field = [
            {
              monitor = "";
              size = "300, 50";
              placeholder_text = "Password";
              outer_color = "rgb(61, 174, 233)";
              inner_color = "rgb(35, 38, 41)";
              font_color = "rgb(239, 240, 241)";
              check_color = "rgb(61, 174, 233)";
              fail_color = "rgb(218, 68, 83)";
              position = "0, -40";
              halign = "center";
              valign = "center";
            }
          ];
          label = [
            {
              monitor = "";
              text = "$TIME";
              font_size = 64;
              color = "rgb(239, 240, 241)";
              position = "0, 140";
              halign = "center";
              valign = "center";
            }
            {
              monitor = "";
              text = ''cmd[update:60000] date +"%A, %d %B"'';
              font_size = 20;
              color = "rgb(189, 195, 199)";
              position = "0, 80";
              halign = "center";
              valign = "center";
            }
            {
              monitor = "";
              text = "$LAYOUT";
              font_size = 16;
              color = "rgb(189, 195, 199)";
              position = "0, -100";
              halign = "center";
              valign = "center";
            }
          ];
        };
      };
    };

    services = {
      mako = {
        enable = true;
        settings = {
          background-color = "#232629";
          text-color = "#eff0f1";
          border-color = "#3daee9";
          border-size = 2;
          border-radius = 4;
          default-timeout = 5000;
        };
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

      hyprpaper = mkIf (cfg.wallpaper != null) {
        enable = true;
        settings = {
          splash = false;
          ipc = false;
          wallpaper = [
            {
              monitor = "";
              path = toString cfg.wallpaper;
              fit_mode = "cover";
            }
          ];
        };
      };

      hyprsunset = {
        enable = true;
        settings = {
          max-gamma = 150;
          profile = [
            {
              time = "07:00";
              identity = true;
            }
            {
              time = "20:00";
              temperature = 4000;
            }
          ];
        };
      };

      hyprpolkitagent.enable = true;
    };
  };
}
