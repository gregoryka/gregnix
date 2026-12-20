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
    enable = lib.mkEnableOption "SSD trim, SMART monitoring, Btrfs scrubbing and udisks2 removable media mounting";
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

      # On-click removable media mounting from file managers and udisksctl
      # (no udiskie auto-mounting).
      udisks2.enable = true;
    };

    environment.systemPackages = with pkgs; [
      btrfs-progs
      compsize
      nvme-cli
      smartmontools
    ];
  };
}
