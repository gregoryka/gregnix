{
  config,
  lib,
  pkgs,

  ...
}:
let
  cfg = config.gregnix.system.boot;
in
{
  options.gregnix.system.boot = {
    enable = lib.mkEnableOption "UEFI boot with systemd-boot";
    secureBoot = lib.mkEnableOption ''
      Secure Boot with Lanzaboote. The keys must exist in /var/lib/sbctl
      (`sbctl create-keys`) before switching to a configuration with this on'';
    rebootForBitlocker = lib.mkEnableOption ''
      systemd-boot's reboot-for-bitlocker: start Windows Boot Manager through
      the firmware (BootNext) instead of chainloading it, so BitLocker's
      PCR 7 binding still unseals'';
  };

  config = lib.mkIf cfg.enable {
    environment.systemPackages = lib.optional cfg.secureBoot pkgs.sbctl;

    boot = {
      lanzaboote = lib.mkIf cfg.secureBoot {
        enable = true;
        package = pkgs.gregnix.lzbt;
        pkiBundle = "/var/lib/sbctl";
        settings = lib.optionalAttrs cfg.rebootForBitlocker {
          reboot-for-bitlocker = true;
        };
      };

      loader = {
        efi = {
          canTouchEfiVariables = true;
          efiSysMountPoint = "/boot";
        };

        systemd-boot = {
          enable = !cfg.secureBoot;
          configurationLimit = 15;
          editor = false;
          inherit (cfg) rebootForBitlocker;
        };

        timeout = 3;
      };
    };
  };
}
