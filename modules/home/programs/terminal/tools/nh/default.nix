{
  config,
  lib,

  ...
}:
let
  inherit (lib) mkIf;

  cfg = config.gregnix.programs.terminal.tools.nh;
in
{
  options.gregnix.programs.terminal.tools.nh = {
    enable = lib.mkEnableOption "nh";
  };

  config = mkIf cfg.enable {
    programs.nh = {
      enable = true;

      clean.enable = true;
    };

    home.sessionVariables = {
      NH_SEARCH_PLATFORM = 1;
    };
  };
}
