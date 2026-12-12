{
  config,
  lib,
  pkgs,
  inputs,

  ...
}:
let
  cfg = config.gregnix.programs.terminal.tools.antigravity-cli;
in
{
  options.gregnix.programs.terminal.tools.antigravity-cli = {
    enable = lib.mkEnableOption "the Antigravity CLI (agy)";
  };

  config = lib.mkIf cfg.enable {
    home.packages = [ inputs.llm-agents.packages.${pkgs.stdenv.hostPlatform.system}.antigravity-cli ];
  };
}
