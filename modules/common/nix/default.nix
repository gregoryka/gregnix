{
  config,
  lib,
  options,
  pkgs,

  ...
}:
let
  inherit (lib.gregnix) mkBoolOpt mkOpt;

  cfg = config.gregnix.nix;
  isLix = cfg.useLix || (lib.getName cfg.package) == "lix";
  isHomeManager = options ? home;
in
{
  options.gregnix.nix = {
    enable = mkBoolOpt true "Whether to manage nix configuration.";
    useLix = mkBoolOpt false "Whether to use Lix as the nix implementation.";
    package =
      mkOpt lib.types.package pkgs.nixVersions.latest
        "Which nix package to use when not using Lix.";
  };

  config = lib.mkIf cfg.enable {
    nix = {
      package = if cfg.useLix then pkgs.lixPackageSets.stable.lix else cfg.package;

      settings = {
        experimental-features = [
          "nix-command"
          "flakes"
          (if isLix then "pipe-operator" else "pipe-operators")
        ];
        use-xdg-base-directories = true;

        # extra- so a user nix.conf adds to the system's caches (cache.nixos.org
        # included) instead of replacing them.
        inherit (lib.importJSON ./caches.json) extra-substituters extra-trusted-public-keys;
      }
      # Only the daemon reads these, so a user nix.conf doesn't get them.
      // lib.optionalAttrs (!isHomeManager) {
        allowed-users = [ config.gregnix.user.name ];
        trusted-users = [ config.gregnix.user.name ];
      };
    }
    // lib.optionalAttrs (!isHomeManager) {
      optimise.automatic = true;
    };
  };
}
