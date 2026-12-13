{
  config,
  lib,
  pkgs,

  ...
}:
let
  inherit (lib) types;
  inherit (lib.gregnix) mkBoolOpt mkOpt;

  cfg = config.gregnix.services.qbittorrent;

  animeDropScript = pkgs.writeShellApplication {
    name = "qbittorrent-anime-drop";
    runtimeInputs = [ pkgs.coreutils ];
    text = ''
      category="''${1:-}"
      content_path="''${2:-}"

      if [[ "$category" != ${lib.escapeShellArg cfg.animeCategory} ]]; then
        exit 0
      fi

      if [[ -z "$content_path" || ! -e "$content_path" ]]; then
        echo "qbittorrent-anime-drop: content path missing: $content_path" >&2
        exit 1
      fi

      drop_dir=${lib.escapeShellArg (toString cfg.animeDropDir)}
      if [[ ! -d "$drop_dir" ]]; then
        echo "qbittorrent-anime-drop: drop directory missing: $drop_dir" >&2
        exit 1
      fi

      cp -a --reflink=auto -- "$content_path" "$drop_dir/"
    '';
  };

  iniUpdates = {
    LegalNotice = {
      Accepted = "true";
    };
    WebUI = {
      Address = "127.0.0.1";
      HostHeaderValidation = "true";
      CSRFProtection = "true";
      AlternativeUIEnabled = lib.boolToString cfg.useVueTorrent;
    }
    // lib.optionalAttrs cfg.useVueTorrent {
      RootFolder = "${pkgs.vuetorrent}/share/vuetorrent";
    };
    BitTorrent = {
      "Session\\DefaultSavePath" = toString cfg.downloadDir;
      "Session\\TempPath" = "${cfg.downloadDir}/incomplete";
      "Session\\TempPathEnabled" = "true";
      "Session\\Preallocation" = "true";
      "Session\\QueueingSystemEnabled" = "false";
      "Session\\DisableAutoTMMByDefault" = "false";
    };
    AutoRun = {
      enabled = lib.boolToString (cfg.animeDropDir != null);
    }
    // lib.optionalAttrs (cfg.animeDropDir != null) {
      program = "${lib.getExe animeDropScript} %L %F";
    };
  };

  iniPatchJson = pkgs.writeText "qbittorrent-ini-patch.json" (builtins.toJSON iniUpdates);
  configFilePath = "${config.services.qbittorrent.profileDir}/qBittorrent/config/qBittorrent.conf";
in
{
  options.gregnix.services.qbittorrent = {
    enable = lib.mkEnableOption "qBittorrent headless daemon (qbittorrent-nox)";
    webuiPort = mkOpt types.port 8080 "Localhost WebUI port for qBittorrent.";
    torrentingPort = mkOpt types.port 51413 "BitTorrent incoming peer listening port.";
    openTorrentPort = mkBoolOpt false "Open only the BitTorrent peer port (TCP/UDP) in the firewall while keeping the WebUI localhost-only.";
    group = mkOpt types.str "media" "Group under which qBittorrent runs.";
    mountPoint =
      mkOpt (types.nullOr types.path) null
        "Mount point required before starting qBittorrent (skipped if unmounted).";
    downloadDir = mkOpt types.path "/data/media/torrents" "Root directory for torrent downloads.";
    animeCategory =
      mkOpt types.str "anime"
        "Torrent category whose completed downloads are cloned to animeDropDir.";
    animeDropDir =
      mkOpt (types.nullOr types.path) null
        "Optional drop directory where completed anime torrents are Btrfs-reflinked for Shoko.";
    useVueTorrent = mkBoolOpt false "Use VueTorrent as the alternative WebUI.";
  };

  config = lib.mkIf cfg.enable {
    services.qbittorrent = {
      enable = true;
      openFirewall = false;
      inherit (cfg) group webuiPort torrentingPort;
    };

    users.groups.${cfg.group} = { };

    networking.firewall = lib.mkIf cfg.openTorrentPort {
      allowedTCPPorts = [ cfg.torrentingPort ];
      allowedUDPPorts = [ cfg.torrentingPort ];
    };

    systemd.services.qbittorrent = {
      after = lib.optional (cfg.mountPoint != null) "media-dirs.service";
      unitConfig = lib.mkIf (cfg.mountPoint != null) {
        RequiresMountsFor = [ cfg.mountPoint ];
        ConditionPathIsMountPoint = cfg.mountPoint;
      };
      # Enforce core localhost/path/autorun keys without overwriting WebUI
      # passwords, categories, or user-edited settings on every restart.
      preStart = ''
        ${lib.getExe pkgs.python3} - ${lib.escapeShellArg configFilePath} ${iniPatchJson} <<'PY'
        import configparser
        import json
        import os
        import sys
        import tempfile

        conf_path, patch_path = sys.argv[1], sys.argv[2]
        os.makedirs(os.path.dirname(conf_path), exist_ok=True)

        cp = configparser.RawConfigParser(delimiters=("=",), strict=False)
        cp.optionxform = str
        if os.path.exists(conf_path):
            cp.read(conf_path, encoding="utf-8")

        with open(patch_path, "r", encoding="utf-8") as f:
            patch = json.load(f)

        for section, items in patch.items():
            if not cp.has_section(section):
                cp.add_section(section)
            for key, value in items.items():
                cp.set(section, key, str(value))

        fd, tmp_path = tempfile.mkstemp(
            dir=os.path.dirname(conf_path),
            prefix=".qBittorrent.conf.",
        )
        try:
            with os.fdopen(fd, "w", encoding="utf-8") as f:
                cp.write(f, space_around_delimiters=False)
            os.replace(tmp_path, conf_path)
        except BaseException:
            if os.path.exists(tmp_path):
                os.unlink(tmp_path)
            raise
        PY
      '';
      serviceConfig.UMask = "0002";
    };
  };
}
