{
  config,
  lib,

  ...
}:
let
  inherit (lib) mkDefault;
  inherit (lib.gregnix) enabled;

  cfg = config.gregnix.suites.common;
in
{
  options.gregnix.suites.common = {
    enable = lib.mkEnableOption "common configuration";
  };

  config = lib.mkIf cfg.enable {
    gregnix = {
      programs.terminal = {
        shell.zsh = mkDefault enabled;

        tools = {
          atuin = mkDefault enabled;
          bat = mkDefault enabled;
          btop = mkDefault enabled;
          direnv = mkDefault enabled;
          dust = mkDefault enabled;
          eza = mkDefault enabled;
          fd = mkDefault enabled;
          fzf = mkDefault enabled;
          git = mkDefault {
            enable = true;
            repoCache = enabled;
          };
          gregnix-secret = mkDefault enabled;
          lazygit = mkDefault enabled;
          man = mkDefault enabled;
          nh = mkDefault enabled;
          nix-index = mkDefault enabled;
          ripgrep = mkDefault enabled;
          sd = mkDefault enabled;
          ssh = mkDefault enabled;
          starship = mkDefault enabled;
          tealdeer = mkDefault enabled;
          vim = mkDefault enabled;
          yazi = mkDefault enabled;
          zellij = mkDefault enabled;
          zoxide = mkDefault enabled;
        };
      };

      services.sops = mkDefault enabled;

      system.xdg = mkDefault enabled;
    };
  };
}
