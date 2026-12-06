{
  config,
  lib,

  ...
}:
let
  cfg = config.gregnix.programs.terminal.tools.nix-index;
in
{
  options.gregnix.programs.terminal.tools.nix-index = {
    enable = lib.mkEnableOption "nix-index";
  };

  config = lib.mkIf cfg.enable {
    programs.nix-index = {
      enable = true;
      enableZshIntegration = true;
    };
  };
}
