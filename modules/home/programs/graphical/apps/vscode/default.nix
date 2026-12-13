{
  config,
  lib,
  pkgs,

  ...
}:
let
  cfg = config.gregnix.programs.graphical.apps.vscode;
in
{
  options.gregnix.programs.graphical.apps.vscode = {
    enable = lib.mkEnableOption "Visual Studio Code";

    package = lib.gregnix.mkOpt lib.types.package (
      if pkgs.stdenv.hostPlatform.isLinux then pkgs.vscode.fhs else pkgs.vscode
    ) "VS Code package to install (defaults to the FHS-wrapped build on Linux).";
  };

  config = lib.mkIf cfg.enable {
    home.packages = [ cfg.package ];
  };
}
