{
  config,
  lib,

  ...
}:
let
  cfg = config.gregnix.programs.terminal.tools.tealdeer;
in
{
  options.gregnix.programs.terminal.tools.tealdeer = {
    enable = lib.mkEnableOption "tealdeer";
  };

  config = lib.mkIf cfg.enable {
    programs.tealdeer.enable = true;
  };
}
