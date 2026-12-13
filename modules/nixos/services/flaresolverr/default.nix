{
  config,
  lib,

  ...
}:
let
  inherit (lib) types;
  inherit (lib.gregnix) mkOpt;

  cfg = config.gregnix.services.flaresolverr;
in
{
  options.gregnix.services.flaresolverr = {
    enable = lib.mkEnableOption "FlareSolverr proxy for Cloudflare-protected indexers";
    port = mkOpt types.port 8191 "Localhost HTTP port for FlareSolverr.";
  };

  config = lib.mkIf cfg.enable {
    services.flaresolverr = {
      enable = true;
      inherit (cfg) port;
      openFirewall = false;
    };

    systemd.services.flaresolverr.environment.HOST = "127.0.0.1";
  };
}
