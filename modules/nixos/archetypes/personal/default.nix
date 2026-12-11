{
  config,
  lib,

  ...
}:
let
  inherit (lib.gregnix) enabled;

  cfg = config.gregnix.archetypes.personal;
in
{
  options.gregnix.archetypes.personal = {
    enable = lib.mkEnableOption "the personal archetype";
  };

  # A personal desktop; machine-specific hardware (GPU, TPM, storage, UPS)
  # stays in the host config.
  config = lib.mkIf cfg.enable {
    gregnix = {
      system = {
        boot = lib.mkDefault enabled;
        fonts = lib.mkDefault enabled;
        networking = lib.mkDefault enabled;
      };

      hardware.audio = lib.mkDefault enabled;

      programs.graphical = {
        wms.hyprland = lib.mkDefault enabled;
        apps._1password = lib.mkDefault enabled;
      };
    };
  };
}
