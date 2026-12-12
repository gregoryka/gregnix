let
  user = "gregory.kanter";
  btrfsOptions = [
    "compress=zstd:1"
    "noatime"
  ];
in
{
  # Disks by PCIe slot, since by-id would publish the serials. The installed
  # system mounts by partition label, so these only matter when formatting.
  disko.devices.disk = {
    # Samsung 960 EVO 250GB. Windows installs into the rest and shares the ESP.
    win = {
      type = "disk";
      device = "/dev/disk/by-path/pci-0000:06:00.0-nvme-1";
      content = {
        type = "gpt";
        partitions = {
          ESP = {
            priority = 1;
            size = "2G";
            type = "EF00";
            content = {
              type = "filesystem";
              format = "vfat";
              extraArgs = [
                "-n"
                "EFI"
              ];
              mountpoint = "/boot";
              mountOptions = [ "umask=0077" ];
            };
          };
          MSR = {
            priority = 2;
            size = "16M";
            type = "0C01";
          };
        };
      };
    };

    # Samsung 970 EVO Plus 2TB.
    main = {
      type = "disk";
      device = "/dev/disk/by-path/pci-0000:02:00.0-nvme-1";
      content = {
        type = "gpt";
        partitions = {
          # Windows D:, formatted as NTFS from Windows or the runbook.
          "Windows-Data" = {
            priority = 1;
            size = "931G";
            type = "0700";
          };
          NixOS = {
            size = "100%";
            type = "8309";
            content = {
              type = "luks";
              name = "cryptroot";
              # AES-256-XTS and Argon2id, pinned instead of cryptsetup defaults.
              extraFormatArgs = [
                "--type"
                "luks2"
                "--label"
                "nixos-crypt"
                "--cipher"
                "aes-xts-plain64"
                "--key-size"
                "512"
                "--pbkdf"
                "argon2id"
              ];
              # TPM2 unlock (PCR 7 + PCR 15 = zero) is enrolled after install.
              settings = {
                allowDiscards = true;
                # Measures the unlock into PCR 15, so the TPM won't unseal
                # again once any volume (even a swapped-in fake) is open.
                crypttabExtraOpts = [
                  "tpm2-device=auto"
                  "tpm2-measure-pcr=yes"
                ];
              };
              content = {
                type = "btrfs";
                extraArgs = [
                  "-f"
                  "-L"
                  "nixos"
                ];
                subvolumes = {
                  "@" = {
                    mountpoint = "/";
                    mountOptions = btrfsOptions;
                  };
                  "@nix" = {
                    mountpoint = "/nix";
                    mountOptions = btrfsOptions;
                  };
                  "@home" = {
                    mountpoint = "/home";
                    mountOptions = btrfsOptions;
                  };
                  "@log" = {
                    mountpoint = "/var/log";
                    mountOptions = btrfsOptions;
                  };
                  "@snapshots" = {
                    mountpoint = "/.snapshots";
                    mountOptions = btrfsOptions;
                  };
                  "@containers" = {
                    mountpoint = "/home/${user}/.local/share/containers";
                    mountOptions = btrfsOptions;
                  };
                  "@games" = {
                    mountpoint = "/home/${user}/Games";
                    mountOptions = btrfsOptions;
                  };
                  "@vms" = {
                    mountpoint = "/home/${user}/VMs";
                    mountOptions = btrfsOptions;
                  };
                };
              };
            };
          };
        };
      };
    };
  };
}
