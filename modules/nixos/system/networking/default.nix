{
  config,
  lib,

  ...
}:
let
  cfg = config.gregnix.system.networking;
in
{
  options.gregnix.system.networking = {
    enable = lib.mkEnableOption "networking with NetworkManager";
    mdns.enable = lib.mkEnableOption "publishing and resolving <hostname>.local with Avahi";
  };

  config = lib.mkIf cfg.enable {
    networking = {
      networkmanager.enable = true;

      # No open ports; services that need one must open it explicitly.
      firewall.enable = true;
    };

    services.avahi = lib.mkIf cfg.mdns.enable {
      enable = true;
      nssmdns4 = true;
      openFirewall = true;
      settings.publish = {
        disable-publishing = false;
        publish-addresses = true;
      };
    };

    gregnix.user.extraGroups = [ "networkmanager" ];
  };
}
