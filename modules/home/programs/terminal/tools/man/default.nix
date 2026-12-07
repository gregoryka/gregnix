{
  config,
  lib,

  ...
}:
let
  cfg = config.gregnix.programs.terminal.tools.man;
in
{
  options.gregnix.programs.terminal.tools.man = {
    enable = lib.mkEnableOption "man page index caches";
  };

  config = lib.mkIf cfg.enable {
    programs.man.generateCaches = true;
  };
}
