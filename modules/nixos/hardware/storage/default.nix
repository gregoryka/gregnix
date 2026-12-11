{
  config,
  lib,
  pkgs,

  ...
}:
let
  cfg = config.gregnix.hardware.storage;
in
{
  options.gregnix.hardware.storage = {
    enable = lib.mkEnableOption "SSD trim, SMART monitoring and Btrfs scrubbing";
  };

  config = lib.mkIf cfg.enable {
    services = {
      fstrim.enable = true;
      smartd.enable = true;

      # Scrubs every Btrfs filesystem in fileSystems.
      btrfs.autoScrub = {
        enable = true;
        interval = "monthly";
      };
    };

    environment.systemPackages = with pkgs; [
      btrfs-progs
      compsize
      nvme-cli
      smartmontools
    ];
  };
}
