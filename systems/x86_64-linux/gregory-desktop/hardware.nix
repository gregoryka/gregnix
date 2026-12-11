{
  config,
  lib,
  modulesPath,
  pkgs,
  ...
}:
{
  # Enables redistributable firmware (iwlwifi, Bluetooth, i915 HuC/DMC).
  imports = [ (modulesPath + "/installer/scan/not-detected.nix") ];

  boot = {
    # USB keyboard for the LUKS prompt, NVMe for root, AHCI for the HDDs.
    initrd.availableKernelModules = [
      "xhci_pci"
      "ahci"
      "nvme"
      "usbhid"
      "usb_storage"
      "sd_mod"
    ];
    kernelModules = [
      "kvm-intel"
      # CPU package/core temperatures.
      "coretemp"
      # Nuvoton NCT6795D Super I/O: fans, board temperatures, voltages.
      "nct6775"
    ];
  };

  hardware = {
    cpu.intel.updateMicrocode = lib.mkDefault config.hardware.enableRedistributableFirmware;
    # Israel's 5/6 GHz channel rules for the AX210.
    wirelessRegulatoryDatabase = true;
  };

  # Unencrypted Btrfs HDD pool (sda/sdb, sdc joins in Phase 8), kept outside
  # /home. nofail: the HDDs are disconnected during the install, and @data
  # only exists after the runbook's Phase 8 conversion; neither may block boot.
  fileSystems = {
    "/data" = {
      device = "/dev/disk/by-uuid/abbcbbf4-447f-4c0d-a74e-142816d9b8d4";
      fsType = "btrfs";
      options = [
        "subvol=@data"
        "compress=zstd:1"
        "noatime"
        "nofail"
        "x-systemd.device-timeout=10s"
      ];
    };
    # Top level, for managing subvolumes: `sudo mount /mnt/pool`.
    "/mnt/pool" = {
      device = "/dev/disk/by-uuid/abbcbbf4-447f-4c0d-a74e-142816d9b8d4";
      fsType = "btrfs";
      options = [
        "subvolid=5"
        "noatime"
        "noauto"
        "nofail"
      ];
    };
  };

  # Stable GPU names for Hyprland's AQ_DRM_DEVICES, which splits on ":" and so
  # can't take /dev/dri/by-path names; cardN numbering isn't stable.
  services.udev.extraRules = ''
    KERNEL=="card*", SUBSYSTEM=="drm", SUBSYSTEMS=="pci", KERNELS=="0000:01:00.0", SYMLINK+="dri/dgpu"
    KERNEL=="card*", SUBSYSTEM=="drm", SUBSYSTEMS=="pci", KERNELS=="0000:00:02.0", SYMLINK+="dri/igpu"
  '';

  environment.systemPackages = [ pkgs.lm_sensors ];
}
