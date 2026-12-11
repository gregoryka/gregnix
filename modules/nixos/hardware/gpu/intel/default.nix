{
  config,
  lib,
  pkgs,

  ...
}:
let
  cfg = config.gregnix.hardware.gpu.intel;
in
{
  options.gregnix.hardware.gpu.intel = {
    enable = lib.mkEnableOption "Intel iGPU video acceleration (VA-API / Quick Sync)";
    generation = lib.mkOption {
      type = lib.types.enum [
        8
        9
        11
        12
      ];
      description = ''
        The iGPU's generation: 8 is Broadwell, 9 Skylake through Comet Lake
        (Kaby Lake, Coffee Lake), 11 Ice Lake and Jasper Lake, 12 Tiger Lake
        and newer, including Arc.
      '';
    };
    opencl = {
      enable = lib.mkEnableOption "OpenCL and Level Zero on the Intel iGPU";
      package = lib.mkOption {
        type = lib.types.package;
        # legacy1 is the last series supporting Gen8, Gen9 and Gen11.
        default =
          if cfg.generation >= 12 then pkgs.intel-compute-runtime else pkgs.intel-compute-runtime-legacy1;
        defaultText = lib.literalExpression "if generation >= 12 then pkgs.intel-compute-runtime else pkgs.intel-compute-runtime-legacy1";
        description = "The OpenCL and Level Zero runtime for the iGPU's generation.";
      };
    };
  };

  config = lib.mkIf cfg.enable {
    gregnix.hardware.opengl.enable = true;

    # iHD covers Broadwell and newer; libva picks it for the i915 render node.
    hardware.graphics.extraPackages = [
      pkgs.intel-media-driver
    ]
    # The oneVPL runtime behind Quick Sync (QSV) APIs. Gen8-11 would need the
    # end-of-life Media SDK, which nixpkgs marks insecure; VA-API covers them.
    ++ lib.optional (cfg.generation >= 12) pkgs.vpl-gpu-rt
    ++ lib.optional cfg.opencl.enable cfg.opencl.package;

    # Loads the HuC firmware, which Gen9 and Gen11 need for low-power (VDENC)
    # Quick Sync encoding but don't load by default. GuC submission isn't
    # supported there, so 2 (HuC only) is the useful value. Gen12+ loads HuC
    # on its own; Gen8 has none.
    boot.kernelParams = lib.optional (cfg.generation == 9 || cfg.generation == 11) "i915.enable_guc=2";
    # The HuC/GuC/DMC blobs are in linux-firmware.
    hardware.enableRedistributableFirmware = lib.mkDefault true;

    environment.systemPackages = [ pkgs.libva-utils ] ++ lib.optional cfg.opencl.enable pkgs.clinfo;
  };
}
