{
  config,
  lib,
  pkgs,

  ...
}:
let
  inherit (lib) types mkIf;
  inherit (lib.gregnix) mkOpt;

  cfg = config.gregnix.programs.terminal.emulators.ghostty;

  isDarwin = pkgs.stdenv.hostPlatform.isDarwin;
  isLinux = pkgs.stdenv.hostPlatform.isLinux;
in
{
  options.gregnix.programs.terminal.emulators.ghostty = with types; {
    enable = lib.mkEnableOption "the Ghostty terminal emulator";

    font = mkOpt str "MonaspiceNe Nerd Font" ''
      `font-family` for Ghostty. Defaults to the Nerd Font-patched variant
      shipped by `pkgs.nerd-fonts.monaspace` (see `gregnix.system.fonts`), so
      terminal icons (eza, starship, etc.) render without a separate
      symbol-fallback font.
    '';
  };

  config = mkIf cfg.enable {
    programs.ghostty = {
      enable = true;

      package = if isDarwin then null else pkgs.ghostty;

      installBatSyntax = isLinux;
      installVimSyntax = isLinux;

      enableZshIntegration = true;

      # See: https://ghostty.org/docs/config/reference
      settings = {
        font-family = cfg.font;
        font-size = 13;

        mouse-hide-while-typing = true;

        window-padding-x = 4;
        window-padding-y = 4;
        window-padding-balance = true;

        notify-on-command-finish = "unfocused";
        notify-on-command-finish-action = "no-bell,notify";
        notify-on-command-finish-after = "10s";

        shell-integration-features = "ssh-terminfo,ssh-env";

        auto-update = "off";
      }
      // lib.optionalAttrs isDarwin {
        macos-option-as-alt = "left";
        macos-titlebar-style = "tabs";
        quit-after-last-window-closed = true;
        window-save-state = "always";
      };
    };
  };
}
