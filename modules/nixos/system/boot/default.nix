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
  };

  config = lib.mkIf cfg.enable {
    environment.systemPackages = lib.optional cfg.secureBoot pkgs.sbctl;

    boot = {
      lanzaboote = lib.mkIf cfg.secureBoot {
        enable = true;
        package = pkgs.gregnix.lzbt;
        pkiBundle = "/var/lib/sbctl";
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
        };

        timeout = 3;
      };
    };
  };
}
