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
  };

  config = lib.mkIf cfg.enable {
    networking = {
      networkmanager.enable = true;

      # No open ports; services that need one must open it explicitly.
      firewall.enable = true;
    };

    gregnix.user.extraGroups = [ "networkmanager" ];
  };
}
