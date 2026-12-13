{
  config,
  lib,

  ...
}:
let
  inherit (lib) types;
  inherit (lib.gregnix) mkOpt;

  cfg = config.gregnix.services.sonarr;
in
{
  options.gregnix.services.sonarr = {
    enable = lib.mkEnableOption "Sonarr TV series manager";
    port = mkOpt types.port 8989 "Localhost HTTP port for Sonarr.";
    group = mkOpt types.str "media" "Group under which Sonarr runs.";
    mountPoint =
      mkOpt (types.nullOr types.path) null
        "Mount point required before starting Sonarr (skipped if unmounted).";
    apiKeyEnvFile =
      mkOpt (types.nullOr types.path) null
        "Environment file setting SONARR__AUTH__APIKEY.";
  };

  config = lib.mkIf cfg.enable {
    services.sonarr = {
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

    systemd.services.sonarr = {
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
