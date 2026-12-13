{
  config,
  lib,

  ...
}:
let
  inherit (lib) types;
  inherit (lib.gregnix) mkOpt;

  cfg = config.gregnix.services.autobrr;
in
{
  options.gregnix.services.autobrr = {
    enable = lib.mkEnableOption "autobrr torrent release automation";
    port = mkOpt types.port 7474 "Localhost HTTP port for autobrr.";
  };

  config = lib.mkIf cfg.enable {
    services.autobrr = {
      enable = true;
      openFirewall = false;
      settings = {
        host = "127.0.0.1";
        inherit (cfg) port;
        checkForUpdates = false;
      };
    };
  };
}
