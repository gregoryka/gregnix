{
  config,
  lib,
  pkgs,

  ...
}:
let
  inherit (lib) mkDefault types;
  inherit (lib.gregnix) enabled mkOpt;

  cfg = config.gregnix.suites.media;
  secretsDir = "/var/lib/media-secrets";
  mediaSubdirs = [
    ""
    "/torrents"
    "/torrents/incomplete"
    "/torrents/tv"
    "/torrents/movies"
    "/torrents/anime"
    "/torrents/other"
    "/drop"
    "/drop/anime"
    "/library"
    "/library/tv"
    "/library/movies"
    "/library/anime"
  ];
in
{
  options.gregnix.suites.media = {
    enable = lib.mkEnableOption "the localhost video library stack (Jellyfin, Shoko, *arr, qBittorrent)";
    dataDir = mkOpt types.path "/data/media" "Root media directory on the shared storage pool.";
    mountPoint =
      mkOpt types.path "/data"
        "Mount point required before starting storage-backed media services.";
    group = mkOpt types.str "media" "Shared POSIX group for hardlink/reflink media access.";
  };

  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion =
          let
            mp = toString cfg.mountPoint;
            dd = toString cfg.dataDir;
          in
          dd == mp || mp == "/" || lib.hasPrefix "${mp}/" dd;
        message = "gregnix.suites.media.dataDir (${toString cfg.dataDir}) must be within mountPoint (${toString cfg.mountPoint}).";
      }
    ];

    users.groups.${cfg.group} = { };
    gregnix.user.extraGroups = [ cfg.group ];

    systemd.services.media-dirs = {
      description = "Create shared media directory hierarchy";
      wantedBy = [ "multi-user.target" ];
      requiredBy = [
        "jellyfin.service"
        "shoko.service"
        "sonarr.service"
        "radarr.service"
        "qbittorrent.service"
      ];
      before = [
        "jellyfin.service"
        "shoko.service"
        "sonarr.service"
        "radarr.service"
        "qbittorrent.service"
      ];
      unitConfig = {
        RequiresMountsFor = [ cfg.mountPoint ];
        ConditionPathIsMountPoint = cfg.mountPoint;
      };
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
        ProtectSystem = "strict";
        ReadWritePaths = [ cfg.mountPoint ];
        PrivateTmp = true;
        NoNewPrivileges = true;
      };
      script = ''
        ${lib.getExe pkgs.python3} - \
          ${lib.escapeShellArg (toString cfg.mountPoint)} \
          ${lib.escapeShellArg (toString cfg.dataDir)} \
          ${lib.escapeShellArg cfg.group} \
          ${lib.concatMapStringsSep " " lib.escapeShellArg mediaSubdirs} <<'PY'
        import grp
        import os
        import sys

        mount_point, data_dir, group_name = sys.argv[1:4]
        subdirs = sys.argv[4:]
        gid = grp.getgrnam(group_name).gr_gid

        rel_base = os.path.relpath(data_dir, mount_point)
        if rel_base == ".." or rel_base.startswith("../"):
            raise ValueError(f"{data_dir!r} is outside {mount_point!r}")
        base_parts = [] if rel_base == "." else rel_base.split("/")


        def ensure_dir(root_fd, mount_dev, parts):
            cur_fd = os.dup(root_fd)
            try:
                for part in parts:
                    if part in ("", ".", ".."):
                        raise ValueError(f"Invalid path component: {part!r}")
                    try:
                        os.mkdir(part, 0o755, dir_fd=cur_fd)
                    except FileExistsError:
                        pass
                    next_fd = os.open(
                        part,
                        os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW,
                        dir_fd=cur_fd,
                    )
                    os.close(cur_fd)
                    cur_fd = next_fd
                    if os.fstat(cur_fd).st_dev != mount_dev:
                        raise RuntimeError(
                            f"Refusing to cross filesystem boundary at {part!r}"
                        )
                os.fchown(cur_fd, 0, gid)
                os.fchmod(cur_fd, 0o2775)
            finally:
                os.close(cur_fd)


        root_fd = os.open(mount_point, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW)
        try:
            mount_dev = os.fstat(root_fd).st_dev
            for sub in subdirs:
                parts = base_parts + [p for p in sub.split("/") if p]
                ensure_dir(root_fd, mount_dev, parts)
        finally:
            os.close(root_fd)
        PY
      '';
    };

    systemd.services.media-api-keys = {
      description = "Generate local API keys for media services";
      wantedBy = [ "multi-user.target" ];
      requiredBy = [
        "sonarr.service"
        "radarr.service"
        "prowlarr.service"
        "recyclarr.service"
      ];
      before = [
        "sonarr.service"
        "radarr.service"
        "prowlarr.service"
        "recyclarr.service"
      ];
      path = [ pkgs.coreutils ];
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
        UMask = "0077";
      };
      script = ''
        install -d -m 0700 -o root -g root ${secretsDir}
        ensure_key() {
          local name="$1"
          local env_var="$2"
          local key_file="${secretsDir}/$name.key"
          local env_file="${secretsDir}/$name.env"
          if [[ ! -s "$key_file" ]]; then
            od -An -tx1 -N16 /dev/urandom | tr -d ' \n' > "$key_file"
            chmod 0600 "$key_file"
          fi
          printf '%s=%s\n' "$env_var" "$(<"$key_file")" > "$env_file.tmp"
          chmod 0600 "$env_file.tmp"
          mv "$env_file.tmp" "$env_file"
        }
        ensure_key sonarr SONARR__AUTH__APIKEY
        ensure_key radarr RADARR__AUTH__APIKEY
        ensure_key prowlarr PROWLARR__AUTH__APIKEY
      '';
    };

    gregnix.services = {
      jellyfin = {
        enable = mkDefault true;
        group = mkDefault cfg.group;
        mountPoint = mkDefault cfg.mountPoint;
      };
      shoko = {
        enable = mkDefault true;
        group = mkDefault cfg.group;
        mountPoint = mkDefault cfg.mountPoint;
        animeDirs = mkDefault [
          "${cfg.dataDir}/drop/anime"
          "${cfg.dataDir}/library/anime"
        ];
      };
      sonarr = {
        enable = mkDefault true;
        group = mkDefault cfg.group;
        mountPoint = mkDefault cfg.mountPoint;
        apiKeyEnvFile = mkDefault "${secretsDir}/sonarr.env";
      };
      radarr = {
        enable = mkDefault true;
        group = mkDefault cfg.group;
        mountPoint = mkDefault cfg.mountPoint;
        apiKeyEnvFile = mkDefault "${secretsDir}/radarr.env";
      };
      prowlarr = {
        enable = mkDefault true;
        apiKeyEnvFile = mkDefault "${secretsDir}/prowlarr.env";
      };
      flaresolverr = mkDefault enabled;
      qbittorrent = {
        enable = mkDefault true;
        group = mkDefault cfg.group;
        mountPoint = mkDefault cfg.mountPoint;
        downloadDir = mkDefault "${cfg.dataDir}/torrents";
        animeDropDir = mkDefault "${cfg.dataDir}/drop/anime";
      };
      autobrr = mkDefault enabled;
      recyclarr = {
        enable = mkDefault true;
        sonarrApiKeyFile = mkDefault "${secretsDir}/sonarr.key";
        radarrApiKeyFile = mkDefault "${secretsDir}/radarr.key";
      };
    };
  };
}
