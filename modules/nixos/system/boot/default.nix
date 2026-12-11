{
  config,
  lib,

  ...
}:
let
  cfg = config.gregnix.system.boot;
in
{
  options.gregnix.system.boot = {
    enable = lib.mkEnableOption "UEFI boot with systemd-boot";
  };

  config = lib.mkIf cfg.enable {
    boot = {
      loader = {
        efi = {
          canTouchEfiVariables = true;
          efiSysMountPoint = "/boot";
        };

        systemd-boot = {
          enable = true;
          configurationLimit = 15;
          editor = false;
        };

        timeout = 3;
      };
    };
  };
}
