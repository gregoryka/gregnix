{
  config,
  lib,
  pkgs,
  osConfig,

  ...
}:
let
  inherit (lib) mkEnableOption mkIf types;
  inherit (lib.gregnix) mkOpt;

  cfg = config.gregnix.services.oo7;

  passwordSecret = "oo7-keyring-password";
  unit = "oo7-daemon.service";
  dropIn = name: "systemd/user/${unit}.d/${name}.conf";
  keyringsDir = "${config.xdg.dataHome}/keyrings/v1";

  # oo7-daemon only creates a keyring through a prompter, which clients
  # connected over SSH don't have, and oo7-cli has no command for it. But
  # oo7-cli writes the keyring file it's given even when it's missing, and
  # `repair` adds nothing, so without a secret it creates an empty one. oo7
  # accepts any password for an empty keyring, and encrypts items added later
  # with the one it was unlocked with. The daemon only discovers keyrings when
  # it starts, so it's restarted to pick up new ones. `systemctl` is the
  # host's, to match its user manager.
  createKeyrings = pkgs.writeShellApplication {
    name = "oo7-create-keyrings";
    runtimeInputs = [ pkgs.oo7 ];
    text = ''
      created=
      for name in "$@"; do
        file=${lib.escapeShellArg keyringsDir}/$name.keyring
        [[ -e $file ]] && continue
        oo7-cli repair --keyring "$file" </dev/null
        created=1
      done
      [[ -z $created ]] || systemctl --user restart ${unit}
    '';
  };
in
{
  options.gregnix.services.oo7 = {
    enable = mkEnableOption "oo7, a Secret Service provider, as a systemd user service (non-NixOS Linux; on NixOS, use `services.oo7`)";

    passwordSopsFile = mkOpt (types.nullOr types.path) null ''
      Path to a sops-encrypted file holding the keyrings' password (see
      `passwordSopsKey`), passed to oo7-daemon as its
      `oo7.keyring-encryption-password` systemd credential, so the keyrings
      unlock when the daemon starts. For hosts without a password login
      (e.g. SSH keys only), where pam_oo7 can't unlock them and the user
      credstore that upstream's unit imports the credential from needs
      systemd 258. The keyrings then stay unlocked: any process of the
      user's can read their items over D-Bus.
    '';

    passwordSopsKey =
      mkOpt types.str "oo7_keyring_password"
        "Key within `passwordSopsFile` holding the password.";

    userNamespaces = mkOpt types.bool true ''
      Whether the user manager can create user namespaces, which
      upstream's sandboxing (`PrivateUsers=`, `ProtectSystem=`,
      `PrivateNetwork=`, ...) needs in a user unit. Where they are
      restricted (e.g. by AppArmor's
      `kernel.apparmor_restrict_unprivileged_userns`), systemd starts the
      daemon without that sandboxing and without an error; set this to
      `false` there to turn those options off explicitly and add ones that
      only need seccomp.
    '';

    collections = mkOpt (types.listOf (types.strMatching "[a-z0-9_]+")) [ ] ''
      Keyrings (Secret Service collections) to create, empty, once the
      daemon has started, for clients that store items in a collection of
      their own but can't answer the password prompt creating one needs
      (e.g. over SSH). Restricted to the characters oo7 keeps in a
      collection's object path, so the path matches the name.
    '';
  };

  config = mkIf cfg.enable {
    assertions = [
      {
        assertion = pkgs.stdenv.hostPlatform.isLinux;
        message = "gregnix.services.oo7 is only supported on Linux.";
      }
      {
        assertion = !(osConfig.services.oo7.enable or false);
        message = "gregnix.services.oo7 conflicts with NixOS's services.oo7; use that instead.";
      }
    ];

    home.packages = [ pkgs.oo7 ];

    systemd.user.packages = [ pkgs.oo7-server ];

    sops.secrets.${passwordSecret} = mkIf (cfg.passwordSopsFile != null) {
      sopsFile = cfg.passwordSopsFile;
      key = cfg.passwordSopsKey;
    };

    xdg.configFile = {
      "systemd/user/default.target.wants/${unit}".source =
        "${pkgs.oo7-server}/share/systemd/user/${unit}";

      # nixpkgs' unit runs NixOS's capability wrapper, /run/wrappers/bin/oo7-daemon.
      ${dropIn "exec"}.text = ''
        [Service]
        Environment=XDG_DATA_HOME=${config.xdg.dataHome}
        ExecStart=
        ExecStart=${pkgs.oo7-server}/libexec/oo7-daemon
      '';

      ${dropIn "sops-password"} = mkIf (cfg.passwordSopsFile != null) {
        text = ''
          [Unit]
          After=sops-nix.service
          Wants=sops-nix.service

          [Service]
          LoadCredential=oo7.keyring-encryption-password:${config.sops.secrets.${passwordSecret}.path}
        '';
      };

      ${dropIn "no-user-namespaces"} = mkIf (!cfg.userNamespaces) {
        text = ''
          [Service]
          PrivateUsers=no
          PrivateDevices=no
          PrivateNetwork=no
          PrivateTmp=no
          ProtectClock=no
          ProtectControlGroups=no
          ProtectKernelModules=no
          ProtectKernelTunables=no
          ProtectSystem=no

          LockPersonality=yes
          RestrictAddressFamilies=AF_UNIX
          RestrictNamespaces=yes
          RestrictRealtime=yes
          RestrictSUIDSGID=yes
          SystemCallArchitectures=native
        '';
      };

      ${dropIn "create-keyrings"} = mkIf (cfg.collections != [ ]) {
        text = ''
          [Unit]
          Wants=oo7-create-keyrings.service
        '';
      };
    };

    systemd.user.services.oo7-create-keyrings = mkIf (cfg.collections != [ ]) {
      Unit = {
        Description = "Create empty oo7 keyrings";
        After = [ unit ];
      };
      Service = {
        Type = "oneshot";
        RemainAfterExit = true;
        ExecStart = "${lib.getExe createKeyrings} ${lib.escapeShellArgs cfg.collections}";
      };
      Install.WantedBy = [ "default.target" ];
    };

    # D-Bus activation, so clients also reach the daemon after it has stopped.
    xdg.dataFile."dbus-1/services/org.freedesktop.secrets.service".text = ''
      [D-BUS Service]
      Name=org.freedesktop.secrets
      Exec=${lib.getExe' pkgs.coreutils "false"}
      SystemdService=${unit}
    '';
  };
}
