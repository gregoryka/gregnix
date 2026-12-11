{
  config,
  lib,
  hostname,

  ...
}:
let
  inherit (lib.gregnix) mkBoolOpt;

  cfg = config.gregnix.system.hostname;
in
{
  options.gregnix.system.hostname = {
    enable = mkBoolOpt true "Whether to set the hostname from the systems/ directory name.";
  };

  config = lib.mkIf cfg.enable {
    networking.hostName = hostname;
  };
}
