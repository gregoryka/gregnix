{
  config,
  lib,

  ...
}:
let
  inherit (lib) types;
  inherit (lib.gregnix) mkOpt;

  cfg = config.gregnix.services.prowlarr;
in
{
  options.gregnix.services.prowlarr = {
    enable = lib.mkEnableOption "Prowlarr indexer manager";
    port = mkOpt types.port 9696 "Localhost HTTP port for Prowlarr.";
    apiKeyEnvFile =
      mkOpt (types.nullOr types.path) null
        "Environment file setting PROWLARR__AUTH__APIKEY.";
  };

  config = lib.mkIf cfg.enable {
    services.prowlarr = {
      enable = true;
      openFirewall = false;
      environmentFiles = lib.optional (cfg.apiKeyEnvFile != null) cfg.apiKeyEnvFile;
      settings = {
        server = {
          bindaddress = "127.0.0.1";
          inherit (cfg) port;
        };
        log.analyticsEnabled = false;
      };
    };

    systemd.services.prowlarr = lib.mkIf (cfg.apiKeyEnvFile != null) {
      after = [ "media-api-keys.service" ];
    };
  };
}
