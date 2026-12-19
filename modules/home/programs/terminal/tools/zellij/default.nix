{
  config,
  lib,
  pkgs,

  ...
}:
let
  cfg = config.gregnix.programs.terminal.tools.zellij;
in
{
  options.gregnix.programs.terminal.tools.zellij = {
    enable = lib.mkEnableOption "zellij";
  };

  config = lib.mkIf cfg.enable {
    programs.zellij = {
      enable = true;
      package = pkgs.zellij;

      settings = {
        default_mode = "locked";
      }
      # On Linux, leave copy_command unset so zellij falls back to OSC 52
      # clipboard escape sequences -- Kitty, Ghostty, and `zellij terminal`
      # handle Wayland selection natively without `wl-copy`, and OSC 52 also
      # forwards over SSH. Targeting `"primary"` populates Wayland primary
      # selection for middle-click paste without clobbering the clipboard;
      # macOS has no primary selection, so over SSH from macOS hold Shift
      # while dragging to let the local terminal select/copy (or pass
      # `zellij options --copy-clipboard system`).
      // lib.optionalAttrs pkgs.stdenv.hostPlatform.isLinux {
        copy_clipboard = "primary";
        terminal = {
          font = "MonaspiceNe Nerd Font";
          font_size = 13;
          padding = 4;
          padding_balance = true;
          hide_pointer_while_typing = true;
        };
      }
      // lib.optionalAttrs pkgs.stdenv.hostPlatform.isDarwin {
        copy_command = "pbcopy";
      };
    };
  };
}
