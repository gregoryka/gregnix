{
  config,
  lib,
  pkgs,

  ...
}:
let
  inherit (lib) mkEnableOption mkIf;
  inherit (lib.gregnix) mkOpt;

  cfg = config.gregnix.programs.terminal.tools.uv;

  package = pkgs.gregnix.uv;

  toml = pkgs.formats.toml { };
  configFile = toml.generate "uv.toml" cfg.settings;

  hasSopsSecrets = config.sops.secrets != { };
in
{
  options.gregnix.programs.terminal.tools.uv = {
    enable = mkEnableOption ''
      uv, with its native credential store. Log in with
      `uv auth login <host> --username <user> --password -`
    '';

    settings = mkOpt toml.type { } ''
      `uv.toml`. Rendered via a sops template when the host has sops
      secrets, so values may use `config.sops.placeholder`.
    '';
  };

  config = mkIf cfg.enable {
    home.packages = [ package ];

    gregnix.programs.terminal.tools.uv.settings = {
      preview-features = [ "native-auth" ];
      system-certs = true;
    };

    sops.templates."uv.toml" = mkIf hasSopsSecrets {
      path = "${config.xdg.configHome}/uv/uv.toml";
      file = configFile;
    };

    xdg.configFile."uv/uv.toml" = mkIf (!hasSopsSecrets) {
      source = configFile;
    };
  };
}
