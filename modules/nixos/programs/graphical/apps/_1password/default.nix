{
  config,
  lib,

  ...
}:
let
  cfg = config.gregnix.programs.graphical.apps._1password;
in
{
  options.gregnix.programs.graphical.apps._1password = {
    enable = lib.mkEnableOption "1Password (GUI app + CLI)";
  };

  config = lib.mkIf cfg.enable {
    programs = {
      _1password.enable = true;
      _1password-gui = {
        enable = true;
        # Lets the CLI and browser integration unlock through the GUI app.
        polkitPolicyOwners = [ config.gregnix.user.name ];
      };
    };
  };
}
