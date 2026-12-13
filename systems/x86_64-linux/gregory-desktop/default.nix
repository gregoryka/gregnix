{ pkgs, ... }:
let
  home = "/home/gregory.kanter";
in
{
  imports = [
    ./disko.nix
    ./hardware.nix
  ];

  gregnix = {
    nix.useLix = true;
    archetypes.personal.enable = true;

    hardware = {
      bluetooth.enable = true;
      gpu = {
        nvidia = {
          enable = true;
          # GTX 1080
          architecture = "pascal";
        };
        intel = {
          enable = true;
          # HD Graphics 630 (Kaby Lake)
          generation = 9;
          opencl.enable = true;
        };
      };
      storage.enable = true;
      tpm.enable = true;
    };

    programs.graphical.apps.steam.enable = true;
    suites.media.enable = true;

    services = {
      jellyfin.hardwareAcceleration = "nvenc";
      nut.enable = true;
      openssh = {
        enable = true;
        authorizedKeys = [
          # Secretive (Secure Enclave) key on the Mac.
          "ecdsa-sha2-nistp384 AAAAE2VjZHNhLXNoYTItbmlzdHAzODQAAAAIbmlzdHAzODQAAABhBF6CFTchqSE3pCwo+MEOFfr8nZSrUxgIIqo1WzuSIunhNgXVqcBrTMRgZ0KFeaCI83iCE/JaVPUhsH1KLKBI3TVqW/Qzbh6MJocKpI5ceogzZ2BM57crYRQ4wm+YWJ41sA=="
        ];
      };
      qbittorrent = {
        openTorrentPort = true;
        useVueTorrent = true;
      };
    };
    system = {
      boot = {
        secureBoot = true;
        rebootForBitlocker = true;
      };
      networking.mdns.enable = true;
    };
  };

  # Newest kernel, like Fedora. If nixpkgs marks the 580 legacy driver broken
  # on a new kernel, pin the previous linuxPackages_7_x until NVIDIA catches up.
  boot.kernelPackages = pkgs.linuxPackages_latest;

  time.timeZone = "Asia/Jerusalem";
  i18n.defaultLocale = "en_IL";
  console.keyMap = "us";
  # Read by the Hyprland home module; doesn't enable an X server.
  services.xserver.xkb = {
    layout = "us,il";
    options = "grp:win_space_toggle";
  };

  zramSwap.enable = true;

  systemd.tmpfiles.rules = [
    # disko creates the subvolume mountpoints under the home directory as
    # root; hand them back to the user.
    "d ${home} 0700 gregory.kanter users -"
    "d ${home}/.local 0755 gregory.kanter users -"
    "d ${home}/.local/share 0755 gregory.kanter users -"
    "d ${home}/.local/share/containers 0700 gregory.kanter users -"
    "d ${home}/Games 0755 gregory.kanter users -"
    "d ${home}/VMs 0755 gregory.kanter users -"
    # No copy-on-write for VM images.
    "h ${home}/VMs - - - - +C"
  ];

  # Back up dotfiles restored from Fedora instead of failing activation.
  home-manager.backupFileExtension = "hm-backup";

  system.stateVersion = "26.11";
}
