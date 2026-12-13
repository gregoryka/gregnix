{
  config,
  lib,
  pkgs,

  ...
}:
let
  cfg = config.gregnix.hardware.tpm;
in
{
  options.gregnix.hardware.tpm = {
    enable = lib.mkEnableOption "Trusted Platform Module 2 (TPM2)";
  };

  config = lib.mkIf cfg.enable {
    security.tpm2 = {
      enable = true;
      # Sets TPM2TOOLS_TCTI and friends so tpm2-tools find the kernel's
      # resource manager (/dev/tpmrm0).
      tctiEnvironment.enable = true;
    };

    # Access to /dev/tpmrm0 without root.
    gregnix.user.extraGroups = [ "tss" ];

    # Provides /run/current-system/sw/bin/request-key so kernel keyring
    # lookups (e.g. ssh-tpm-agent PIN caching) return ENOKEY instead of ENOENT.
    environment.systemPackages = [ pkgs.keyutils ];
  };
}
