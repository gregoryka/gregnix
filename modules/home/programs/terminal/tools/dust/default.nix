{
  config,
  lib,
  pkgs,

  ...
}:
let
  cfg = config.gregnix.programs.terminal.tools.dust;
in
{
  options.gregnix.programs.terminal.tools.dust = {
    enable = lib.mkEnableOption "dust";
  };

  config = lib.mkIf cfg.enable {
    home.packages = [ pkgs.dust ];
  };
}
