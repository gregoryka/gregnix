{
  config,
  lib,
  pkgs,

  ...
}:
let
  cfg = config.gregnix.hardware.audio;
in
{
  options.gregnix.hardware.audio = {
    enable = lib.mkEnableOption "audio with PipeWire";
  };

  config = lib.mkIf cfg.enable {
    security.rtkit.enable = true;

    services = {
      pipewire = {
        enable = true;
        alsa = {
          enable = true;
          support32Bit = pkgs.stdenv.hostPlatform.isx86_64;
        };
        pulse.enable = true;
        wireplumber.enable = true;
      };
      pulseaudio.enable = false;
    };

    environment.systemPackages = [ pkgs.pavucontrol ];
  };
}
