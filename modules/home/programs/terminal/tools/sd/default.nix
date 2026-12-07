{
  config,
  lib,
  pkgs,

  ...
}:
let
  cfg = config.gregnix.programs.terminal.tools.sd;
in
{
  options.gregnix.programs.terminal.tools.sd = {
    enable = lib.mkEnableOption "sd";
  };

  config = lib.mkIf cfg.enable {
    home.packages = [ pkgs.sd ];
  };
}
