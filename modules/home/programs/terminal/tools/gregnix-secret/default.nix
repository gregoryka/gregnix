{
  config,
  lib,
  pkgs,

  ...
}:
let
  inherit (lib) mkEnableOption mkIf;

  cfg = config.gregnix.programs.terminal.tools.gregnix-secret;
in
{
  options.gregnix.programs.terminal.tools.gregnix-secret = {
    enable = mkEnableOption ''
      gregnix-secret, which keeps named secrets for tools that only read
      them from their environment in the platform secret store (the
      Keychain on Darwin, the Secret Service on Linux, e.g.
      `gregnix.services.oo7`). Store one with `gregnix-secret set <name>`
      (secret on stdin, or prompted for)
    '';
  };

  config = mkIf cfg.enable {
    home.packages = [ pkgs.gregnix.gregnix-secret ];
  };
}
