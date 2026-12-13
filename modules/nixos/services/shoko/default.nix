{
  config,
  lib,

  ...
}:
let
  inherit (lib) types;
  inherit (lib.gregnix) mkOpt;

  cfg = config.gregnix.services.shoko;
in
{
  options.gregnix.services.shoko = {
    enable = lib.mkEnableOption "Shoko Server anime library manager";
    group = mkOpt types.str "media" "Group granted shared access to anime directories.";
    mountPoint =
      mkOpt (types.nullOr types.path) null
        "Mount point required before starting Shoko (skipped if unmounted).";
    animeDirs = mkOpt (types.listOf types.path) [
      "/data/media/drop/anime"
      "/data/media/library/anime"
    ] "Anime directories exposed read-write to the sandboxed Shoko service.";
  };

  config = lib.mkIf cfg.enable {
    services.shoko = {
      enable = true;
      openFirewall = false;
    };

    users.groups.${cfg.group} = { };

    systemd.services.shoko = {
      after = lib.optional (cfg.mountPoint != null) "media-dirs.service";
      unitConfig = lib.mkIf (cfg.mountPoint != null) {
        RequiresMountsFor = [ cfg.mountPoint ];
        ConditionPathIsMountPoint = cfg.mountPoint;
      };
      serviceConfig = {
        SupplementaryGroups = [ cfg.group ];
        UMask = "0002";
        ReadWritePaths = cfg.animeDirs;
      };
    };
  };
}
