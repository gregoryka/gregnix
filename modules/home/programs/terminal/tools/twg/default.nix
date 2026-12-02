{
  config,
  lib,
  pkgs,

  ...
}:
let
  inherit (lib) mkEnableOption mkIf types;
  inherit (lib.gregnix) mkOpt mkSecretsWrapper;

  cfg = config.gregnix.programs.terminal.tools.twg;

  package = pkgs.gregnix.twg;
  skills = pkgs.gregnix.twg-skills;

  twgWrapped = mkSecretsWrapper {
    inherit pkgs package;
    inherit (config.sops) age;

    # DO_NOT_TRACK turns off twg's runtime telemetry. TWG_SECRET_STORE
    # makes `twg login` and `twg auth storage migrate` use the encrypted
    # store, whose root key is in the Keychain on Darwin and comes from
    # `storageKeySopsFile` elsewhere; other commands ignore it.
    env = {
      DO_NOT_TRACK = "1";
      TWG_SECRET_STORE = "keychain";
    };

    sopsEnv = lib.optionalAttrs (cfg.storageKeySopsFile != null) {
      TWG_AUTH_STORAGE_KEY = {
        sopsFile = cfg.storageKeySopsFile;
        key = cfg.storageKeySopsKey;
      };
    };
  };

  skillEntries = lib.genAttrs skills.skillNames (name: "${skills}/${name}");
in
{
  options.gregnix.programs.terminal.tools.twg = {
    enable = mkEnableOption "twg, Atlassian's Teamwork Graph CLI";

    storageKeySopsFile = mkOpt (types.nullOr types.path) null ''
      Path to a sops-encrypted file holding the root key of twg's encrypted
      credential store (see `storageKeySopsKey`): an unpadded base64url
      encoding of 32 random bytes. A wrapper exports it as
      `TWG_AUTH_STORAGE_KEY`, decrypted fresh on every invocation, so the
      OAuth tokens in `~/.config/twg/auth-storage/auth.db` stay encrypted
      at rest. For hosts without an OS vault, where twg would otherwise keep
      them in plain text; leave `null` on Darwin, where the root key is in
      twg's own Keychain item.

      Sign in once with `twg consent --agree` and `twg login`, then check
      `twg doctor --basic`.
    '';

    storageKeySopsKey =
      mkOpt types.str "twg_auth_storage_key"
        "Key within `storageKeySopsFile` holding the root key.";
  };

  config = mkIf cfg.enable {
    home.packages = [ twgWrapped ];

    gregnix.programs.terminal.tools.claude-code.skills = skillEntries;
    gregnix.programs.terminal.tools.devin.skills = skillEntries;
  };
}
