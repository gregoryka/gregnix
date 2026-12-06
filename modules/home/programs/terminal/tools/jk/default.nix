{
  config,
  lib,
  pkgs,

  ...
}:
let
  inherit (lib) mkEnableOption mkIf;

  cfg = config.gregnix.programs.terminal.tools.jk;

  package = pkgs.gregnix.jk;
in
{
  options.gregnix.programs.terminal.tools.jk = {
    enable = mkEnableOption ''
      jk, a GitHub CLI-style client for Jenkins. jk manages its own contexts
      (one per Jenkins controller) in its `config.yaml`, and keeps their API
      tokens in its secret store (the Keychain on Darwin, the Secret Service
      on Linux, e.g. `gregnix.services.oo7`). Add each with `jk auth login
      <url> --name <context> --username <user> --with-token` (token on
      stdin)
    '';
  };

  config = mkIf cfg.enable {
    home.packages = [ package ];

    # jk keeps its tokens in a Secret Service collection of its own.
    gregnix.services.oo7.collections = [ "jk" ];

    gregnix.programs.terminal.tools.claude-code.skills.jk = "${package}/share/jk/skills/jk";
    gregnix.programs.terminal.tools.devin.skills.jk = "${package}/share/jk/skills/jk";
  };
}
