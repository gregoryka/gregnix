{
  config,
  lib,

  ...
}:
let
  cfg = config.gregnix.hardware.opengl;
in
{
  options.gregnix.hardware.opengl = {
    enable = lib.mkEnableOption "OpenGL/Vulkan (including 32-bit for Steam and Wine)";
  };

  config = lib.mkIf cfg.enable {
    hardware.graphics = {
      enable = true;
      enable32Bit = true;
    };
  };
}
