{
  config,
  lib,
  pkgs,

  ...
}:
let
  inherit (lib) types;
  inherit (lib.gregnix) mkOpt;

  cfg = config.gregnix.user;
in
{
  options.gregnix.user = {
    name = mkOpt types.str "gregory.kanter" "The user account.";
    fullName = mkOpt types.str "Gregory Kanter" "The full name of the user.";
    uid = mkOpt types.int 1000 "The uid for the user account.";
    extraGroups = mkOpt (types.listOf types.str) [ ] "Groups for the user to be assigned.";
  };

  config = {
    # Mutable users: the password is set with `passwd` and lives only in
    # /etc/shadow, never in this repo.
    users.users.${cfg.name} = {
      inherit (cfg) uid;
      description = cfg.fullName;
      isNormalUser = true;
      group = "users";
      home = "/home/${cfg.name}";
      shell = pkgs.zsh;
      extraGroups = [ "wheel" ] ++ cfg.extraGroups;
    };

    # Required for the zsh login shell above; also read by the home-manager
    # zsh module through osConfig.
    programs.zsh.enable = true;
  };
}
