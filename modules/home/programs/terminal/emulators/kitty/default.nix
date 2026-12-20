{
  config,
  lib,
  pkgs,

  ...
}:
let
  inherit (lib) types mkIf;
  inherit (lib.gregnix) mkOpt;

  cfg = config.gregnix.programs.terminal.emulators.kitty;

  isDarwin = pkgs.stdenv.hostPlatform.isDarwin;
  isLinux = pkgs.stdenv.hostPlatform.isLinux;
in
{
  options.gregnix.programs.terminal.emulators.kitty = with types; {
    enable = lib.mkEnableOption "the kitty terminal emulator";

    font = mkOpt str "MonaspiceNe Nerd Font" ''
      `font_family` for kitty. Defaults to the Nerd Font-patched variant
      shipped by `pkgs.nerd-fonts.monaspace` (see `gregnix.system.fonts`), so
      terminal icons (eza, starship, etc.) render without a separate
      symbol-fallback font.
    '';
  };

  config = mkIf cfg.enable {
    programs.kitty = {
      enable = true;
      enableGitIntegration = true;

      package = if isDarwin then null else pkgs.kitty;

      darwinLaunchOptions = lib.optionals isDarwin [ "--single-instance" ];

      settings =
        lib.recursiveUpdate
          {
            # Font
            font_family = cfg.font;
            font_size = 13;

            # Scrollback
            scrollback_lines = 20000;

            # Terminal bell
            enable_audio_bell = false;

            # Window layout
            window_padding_width = 4;
            confirm_os_window_close = "-1 count-background";

            # Tabs
            tab_bar_style = "powerline";

            # Clipboard & notifications
            strip_trailing_spaces = "smart";
            notify_on_cmd_finish = "unfocused 10.0 notify";

            # Misc behavior
            update_check_interval = 0;
          }
          (
            if isDarwin then
              {
                macos_option_as_alt = "left";
                macos_titlebar_color = "background";
                macos_quit_when_last_window_closed = true;
              }
            else if isLinux then
              {
                hide_window_decorations = "yes";
              }
            else
              { }
          );

      # Keep Kitty's built-in shortcuts (which include --allow-fallback for
      # non-Latin layouts such as Hebrew) and only override tab/window creation
      # to preserve the current working directory.
      keybindings = {
        "--allow-fallback=shifted,ascii kitty_mod+enter" = "new_window_with_cwd";
        "--allow-fallback=shifted,ascii kitty_mod+t" = "new_tab_with_cwd";
      }
      // lib.optionalAttrs isDarwin {
        "--allow-fallback=shifted,ascii cmd+enter" = "new_window_with_cwd";
        "--allow-fallback=shifted,ascii cmd+t" = "new_tab_with_cwd";
      };

      shellIntegration.enableZshIntegration = true;
    };
  };
}
