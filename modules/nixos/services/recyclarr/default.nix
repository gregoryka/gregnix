{
  config,
  lib,

  ...
}:
let
  inherit (lib) types;
  inherit (lib.gregnix) mkOpt;

  cfg = config.gregnix.services.recyclarr;

  defaultConfiguration =
    lib.optionalAttrs (cfg.sonarrApiKeyFile != null) {
      sonarr.web-1080p = {
        base_url = "http://127.0.0.1:${toString cfg.sonarrPort}";
        api_key._secret = cfg.sonarrApiKeyFile;
        quality_definition.type = "series";
        quality_profiles = [
          {
            # TRaSH Guides: WEB-1080p (non-anime series)
            trash_id = "72dae194fc92bf828f32cde7744e51a1";
            reset_unmatched_scores.enabled = true;
          }
        ];
      };
    }
    // lib.optionalAttrs (cfg.radarrApiKeyFile != null) {
      radarr.hd-bluray-web = {
        base_url = "http://127.0.0.1:${toString cfg.radarrPort}";
        api_key._secret = cfg.radarrApiKeyFile;
        quality_definition.type = "movie";
        quality_profiles = [
          {
            # TRaSH Guides: HD Bluray + WEB
            trash_id = "d1d67249d3890e49bc12e275d989a7e9";
            reset_unmatched_scores.enabled = true;
          }
        ];
      };
    };
in
{
  options.gregnix.services.recyclarr = {
    enable = lib.mkEnableOption "Recyclarr TRaSH Guides synchronization for Sonarr and Radarr";
    schedule = mkOpt types.str "daily" "Systemd calendar expression for Recyclarr sync runs.";
    sonarrPort = lib.mkOption {
      type = types.port;
      default = config.gregnix.services.sonarr.port;
      defaultText = lib.literalExpression "config.gregnix.services.sonarr.port";
      description = "Localhost HTTP port of Sonarr.";
    };
    radarrPort = lib.mkOption {
      type = types.port;
      default = config.gregnix.services.radarr.port;
      defaultText = lib.literalExpression "config.gregnix.services.radarr.port";
      description = "Localhost HTTP port of Radarr.";
    };
    sonarrApiKeyFile =
      mkOpt (types.nullOr types.path) null
        "Path to the file containing Sonarr's API key.";
    radarrApiKeyFile =
      mkOpt (types.nullOr types.path) null
        "Path to the file containing Radarr's API key.";
    configuration =
      mkOpt types.attrs defaultConfiguration
        "Recyclarr v8 YAML configuration as a Nix attribute set.";
  };

  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion = cfg.configuration != { };
        message = "gregnix.services.recyclarr requires sonarrApiKeyFile/radarrApiKeyFile or an explicit configuration.";
      }
    ];

    services.recyclarr = {
      enable = true;
      inherit (cfg) schedule configuration;
    };

    systemd.services.recyclarr = {
      after = [
        "media-api-keys.service"
        "sonarr.service"
        "radarr.service"
      ];
      serviceConfig = {
        StateDirectoryMode = "0700";
        UMask = "0077";
      };
    };
  };
}
