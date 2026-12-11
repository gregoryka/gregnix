{
  config,
  lib,

  ...
}:
let
  cfg = config.gregnix.hardware.bluetooth;
in
{
  options.gregnix.hardware.bluetooth = {
    enable = lib.mkEnableOption "Bluetooth with BlueZ";
  };

  config = lib.mkIf cfg.enable {
    # PipeWire's WirePlumber picks up BlueZ audio devices on its own.
    hardware.bluetooth = {
      enable = true;
      powerOnBoot = true;
    };

    services.blueman.enable = true;
  };
}
