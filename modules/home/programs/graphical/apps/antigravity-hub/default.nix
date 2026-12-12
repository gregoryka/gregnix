{
  config,
  lib,
  pkgs,
  inputs,

  ...
}:
let
  cfg = config.gregnix.programs.graphical.apps.antigravity-hub;
in
{
  options.gregnix.programs.graphical.apps.antigravity-hub = {
    enable = lib.mkEnableOption "Antigravity, the multi-agent desktop app";
  };

  config = lib.mkIf cfg.enable {
    home.packages = [ inputs.llm-agents.packages.${pkgs.stdenv.hostPlatform.system}.antigravity-hub ];
  };
}
