{
  config,
  lib,

  ...
}:
let
  inherit (lib) types;
  inherit (lib.gregnix) mkOpt;

  cfg = config.gregnix.services.radarr;
in
{
  options.gregnix.services.radarr = {
    enable = lib.mkEnableOption "Radarr movie manager";
    port = mkOpt types.port 7878 "Localhost HTTP port for Radarr.";
    group = mkOpt types.str "media" "Group under which Radarr runs.";
    mountPoint =
      mkOpt (types.nullOr types.path) null
        "Mount point required before starting Radarr (skipped if unmounted).";
    apiKeyEnvFile =
      mkOpt (types.nullOr types.path) null
        "Environment file setting RADARR__AUTH__APIKEY.";
  };

  config = lib.mkIf cfg.enable {
    services.radarr = {
      enable = true;
      openFirewall = false;
      inherit (cfg) group;
      environmentFiles = lib.optional (cfg.apiKeyEnvFile != null) cfg.apiKeyEnvFile;
      settings = {
        server = {
          bindaddress = "127.0.0.1";
          inherit (cfg) port;
        };
        log.analyticsEnabled = false;
      };
    };

    users.groups.${cfg.group} = { };

    systemd.services.radarr = {
      after =
        lib.optional (cfg.mountPoint != null) "media-dirs.service"
        ++ lib.optional (cfg.apiKeyEnvFile != null) "media-api-keys.service";
      unitConfig = lib.mkIf (cfg.mountPoint != null) {
        RequiresMountsFor = [ cfg.mountPoint ];
        ConditionPathIsMountPoint = cfg.mountPoint;
      };
      serviceConfig.UMask = lib.mkForce "0002";
    };
  };
}
