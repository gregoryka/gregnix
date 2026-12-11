{
  config,
  lib,

  ...
}:
let
  inherit (lib) mkDefault;

  cfg = config.gregnix.hardware.gpu.nvidia;
  # Pre-Turing: no GSP, so no open kernel modules.
  legacy = lib.elem cfg.architecture [
    "maxwell"
    "pascal"
    "volta"
  ];
in
{
  options.gregnix.hardware.gpu.nvidia = {
    enable = lib.mkEnableOption "the proprietary NVIDIA driver";
    architecture = lib.mkOption {
      type = lib.types.enum [
        "maxwell"
        "pascal"
        "volta"
        "turing"
        "ampere"
        "ada"
        "blackwell"
      ];
      description = ''
        The GPU's architecture: maxwell is GTX 9xx, pascal GTX 10xx, volta
        Titan V, turing GTX 16xx and RTX 20xx, ampere RTX 30xx, ada RTX 40xx,
        blackwell RTX 50xx. Picks the driver branch and kernel modules.
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    gregnix.hardware.opengl.enable = true;

    # Loads the driver; doesn't enable an X server.
    services.xserver.videoDrivers = [ "nvidia" ];

    hardware.nvidia = {
      # Maxwell, Pascal and Volta need the 580 legacy branch: `stable` (595+)
      # dropped them, and the open kernel modules only support Turing and
      # newer. nixos-hardware's common/gpu/nvidia/<architecture> profiles
      # track the same choice; check them when nixpkgs renames or drops this
      # branch.
      package = mkDefault (
        if legacy then
          config.boot.kernelPackages.nvidiaPackages.legacy_580
        else
          config.boot.kernelPackages.nvidiaPackages.stable
      );
      open = mkDefault (!legacy);

      modesetting.enable = true;
      # Saves VRAM across suspend, which Wayland compositors need to resume.
      powerManagement.enable = mkDefault true;
      nvidiaSettings = mkDefault false;
    };
  };
}
