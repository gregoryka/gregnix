{
  config,
  lib,
  pkgs,

  ...
}:
let
  inherit (lib) types mkIf;
  inherit (lib.gregnix) mkOpt;

  cfg = config.gregnix.user;
in
{
  options.gregnix.user = {
    name = mkOpt types.str "gregory.kanter" "The user account.";
    email = mkOpt types.str "gregory.kanter@example.com" "The email of the user.";
    fullName = mkOpt types.str "Gregory Kanter" "The full name of the user.";
    uid = mkOpt (types.nullOr types.int) 501 "The uid for the user account.";
  };

  config = {
    users.users.${cfg.name} = {
      uid = mkIf (cfg.uid != null) cfg.uid;
      shell = pkgs.zsh;
      home = "/Users/${cfg.name}";
    };

    # Explicit, matching the login shell set above -- true is already
    # nix-darwin's own default, but relying on that silently would make
    # `hasSystemZsh` in the home-manager zsh module (which reads this same
    # option through osConfig) depend on an upstream default nobody here
    # would notice changing.
    programs.zsh.enable = true;

    system.activationScripts.postActivation.text = ''
      install -m 0644 ${pkgs.writeText "paths.d-50-nix-per-user" ''
        /etc/profiles/per-user/${cfg.name}/bin
      ''} /etc/paths.d/50-nix-per-user
    '';
  };
}
