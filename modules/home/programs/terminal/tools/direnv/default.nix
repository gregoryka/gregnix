{
  config,
  lib,
  pkgs,

  ...
}:
let
  inherit (lib) mkIf;

  cfg = config.gregnix.programs.terminal.tools.direnv;
in
{
  options.gregnix.programs.terminal.tools.direnv = {
    enable = lib.mkEnableOption "direnv";
  };

  config = mkIf cfg.enable {
    programs.direnv = {
      enable = true;
      nix-direnv = {
        enable = true;
        # Evaluate with the same Nix implementation as the rest of the machine.
        package =
          if config.gregnix.nix.useLix then pkgs.lixPackageSets.stable.nix-direnv else pkgs.nix-direnv;
      };
      silent = true;
    };
  };
}
