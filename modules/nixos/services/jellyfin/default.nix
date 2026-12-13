{
  config,
  lib,
  pkgs,

  ...
}:
let
  inherit (lib) types;
  inherit (lib.gregnix) mkBoolOpt mkOpt;

  cfg = config.gregnix.services.jellyfin;
  nvidiaCfg = config.gregnix.hardware.gpu.nvidia;
  isNvenc = cfg.hardwareAcceleration == "nvenc";
  hasHwAccel = cfg.hardwareAcceleration != "none";
  nvidiaArch = if nvidiaCfg.enable then nvidiaCfg.architecture else null;
  isPascalOrNewer = lib.elem nvidiaArch [
    "pascal"
    "volta"
    "turing"
    "ampere"
    "ada"
    "blackwell"
  ];
  accelDevice =
    if cfg.hardwareAccelerationDevice != null then
      cfg.hardwareAccelerationDevice
    else if isNvenc then
      "/dev/nvidia0"
    else
      "/dev/dri/renderD128";
in
{
  options.gregnix.services.jellyfin = {
    enable = lib.mkEnableOption "Jellyfin media server";
    group = mkOpt types.str "media" "Group under which Jellyfin runs.";
    mountPoint =
      mkOpt (types.nullOr types.path) null
        "Mount point required before starting Jellyfin (skipped if unmounted).";
    hardwareAcceleration = mkOpt (types.enum [
      "none"
      "nvenc"
      "vaapi"
      "qsv"
    ]) "none" "Hardware acceleration backend for Jellyfin transcoding.";
    hardwareAccelerationDevice =
      mkOpt (types.nullOr types.path) null
        "Device node for hardware transcoding (defaults to /dev/nvidia0 for nvenc and /dev/dri/renderD128 for vaapi/qsv).";
    forceEncodingConfig = mkBoolOpt true "Declaratively manage Jellyfin's encoding.xml on startup.";
  };

  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion = isNvenc -> nvidiaCfg.enable;
        message = "gregnix.services.jellyfin.hardwareAcceleration = \"nvenc\" requires gregnix.hardware.gpu.nvidia.enable = true.";
      }
    ];

    services.jellyfin = {
      enable = true;
      openFirewall = false;
      inherit (cfg) group forceEncodingConfig;
      hardwareAcceleration = lib.mkIf hasHwAccel {
        enable = true;
        type = cfg.hardwareAcceleration;
        device = accelDevice;
      };
      transcoding = lib.mkIf isNvenc {
        enableHardwareEncoding = true;
        enableToneMapping = true;
        hardwareDecodingCodecs = {
          h264 = lib.mkDefault true;
          # Maxwell GM200/GM204 lack fixed-function HEVC/VP9 decode (only GM206
          # supports them); gate on Pascal+ by default while allowing overrides.
          hevc = lib.mkDefault isPascalOrNewer;
          hevc10bit = lib.mkDefault isPascalOrNewer;
          mpeg2 = lib.mkDefault true;
          vc1 = lib.mkDefault true;
          vp8 = lib.mkDefault true;
          vp9 = lib.mkDefault isPascalOrNewer;
          av1 = lib.mkDefault (
            lib.elem nvidiaArch [
              "ampere"
              "ada"
              "blackwell"
            ]
          );
        };
        hardwareEncodingCodecs = {
          hevc = lib.mkDefault true;
          av1 = lib.mkDefault (
            lib.elem nvidiaArch [
              "ada"
              "blackwell"
            ]
          );
        };
      };
    };

    users.groups.${cfg.group} = { };

    users.users.jellyfin.extraGroups = lib.mkIf hasHwAccel [
      "video"
      "render"
    ];

    boot.kernelModules = lib.mkIf isNvenc [ "nvidia_uvm" ];

    # Ensure /dev/nvidia-uvm device nodes exist as root before Jellyfin starts
    # inside its capability-stripped systemd sandbox.
    systemd.services.jellyfin-nvidia-devices = lib.mkIf isNvenc {
      description = "Create NVIDIA UVM device nodes for Jellyfin";
      before = [ "jellyfin.service" ];
      requiredBy = [ "jellyfin.service" ];
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
        ExecStart = "${lib.getExe' pkgs.nvidia-modprobe "nvidia-modprobe"} -u -c 0";
      };
    };

    systemd.services.jellyfin = {
      after = lib.optional (cfg.mountPoint != null) "media-dirs.service";
      unitConfig = lib.mkIf (cfg.mountPoint != null) {
        RequiresMountsFor = [ cfg.mountPoint ];
        ConditionPathIsMountPoint = cfg.mountPoint;
      };
      # Upstream jellyfin.nix skips encoding.xml when hardwareAcceleration is
      # disabled; reset an existing file back to none when switching to "none".
      preStart = lib.mkIf (!hasHwAccel && cfg.forceEncodingConfig) ''
        encodingXml=${lib.escapeShellArg "${config.services.jellyfin.configDir}/encoding.xml"}
        if [[ -e $encodingXml ]]; then
          ${lib.getExe pkgs.python3} - "$encodingXml" <<'PY'
        import re
        import shutil
        import sys
        import time

        path = sys.argv[1]
        with open(path, "r", encoding="utf-8") as f:
            text = f.read()

        updated = re.sub(
            r"<HardwareAccelerationType>[^<]*</HardwareAccelerationType>",
            "<HardwareAccelerationType>none</HardwareAccelerationType>",
            text,
            count=1,
        )
        updated = re.sub(
            r"<EnableHardwareEncoding>[^<]*</EnableHardwareEncoding>",
            "<EnableHardwareEncoding>false</EnableHardwareEncoding>",
            updated,
            count=1,
        )
        if updated != text:
            backup = f"{path}.backup-{time.strftime('%Y-%m-%dT%H_%M_%SZ', time.gmtime())}"
            shutil.copy2(path, backup)
            with open(path, "w", encoding="utf-8") as f:
                f.write(updated)
        PY
        fi
      '';
      serviceConfig = lib.mkIf isNvenc {
        PrivateUsers = lib.mkForce false;
        DeviceAllow = [
          "/dev/nvidiactl rw"
          "/dev/nvidia-uvm rw"
          "/dev/nvidia-uvm-tools rw"
          "/dev/nvidia-modeset rw"
          "char-nvidia-frontend rw"
          "char-nvidia-uvm rw"
          "char-drm rw"
        ];
      };
    };
  };
}
