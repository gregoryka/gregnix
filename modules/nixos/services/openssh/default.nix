{
  config,
  lib,

  ...
}:
let
  inherit (lib) types;
  inherit (lib.gregnix) mkOpt;

  cfg = config.gregnix.services.openssh;
  userName = config.gregnix.user.name;
in
{
  options.gregnix.services.openssh = {
    enable = lib.mkEnableOption "an OpenSSH server (public key login only)";
    authorizedKeys = mkOpt (types.listOf types.str) [ ] "Public keys allowed to log in as the user.";
  };

  config = lib.mkIf cfg.enable {
    services.openssh = {
      enable = true;
      openFirewall = true;

      settings = {
        AllowUsers = [ userName ];
        AuthenticationMethods = "publickey";
        KbdInteractiveAuthentication = false;
        PasswordAuthentication = false;
        PermitRootLogin = "no";
        X11Forwarding = false;
      };
    };

    # Written to /etc/ssh/authorized_keys.d, which sshd reads alongside
    # ~/.ssh/authorized_keys.
    users.users.${userName}.openssh.authorizedKeys.keys = cfg.authorizedKeys;

    assertions = [
      {
        assertion = cfg.authorizedKeys != [ ];
        message = "gregnix.services.openssh: password login is off, so authorizedKeys can't be empty.";
      }
    ];
  };
}
