{
  inputs,
  lib,
  self,
  ...
}:
{
  imports = [ inputs.git-hooks-nix.flakeModule ];

  perSystem =
    {
      pkgs,
      self',
      system,
      ...
    }:
    {
      pre-commit = {
        check.enable = false;

        settings.hooks = {
          check-merge-conflicts = {
            enable = true;
            args = [ "--assume-in-merge" ];
          };

          # Checks the subject a fixup!/amend!/squash! commit wraps, so those
          # can be committed; convco-pre-push keeps them from being pushed.
          convco = {
            enable = true;
            entry = lib.mkForce "${pkgs.writeShellScript "convco-commit-msg" ''
              ${lib.getExe pkgs.gnused} -E '1s/^((fixup|amend|squash)! )+//' "$1" |
                ${lib.getExe pkgs.convco} check --from-stdin
            ''}";
          };

          convco-pre-push = {
            enable = true;
            name = "convco (pushed commits)";
            # pre-commit sets neither ref when the pushed history reaches a
            # root commit; then the whole local branch is checked.
            entry = "${pkgs.writeShellScript "convco-pre-push" ''
              exec ${lib.getExe pkgs.convco} check \
                "''${PRE_COMMIT_FROM_REF:+$PRE_COMMIT_FROM_REF..}''${PRE_COMMIT_TO_REF:-$PRE_COMMIT_LOCAL_BRANCH}"
            ''}";
            stages = [ "pre-push" ];
            pass_filenames = false;
            always_run = true;
          };

          gitleaks = {
            enable = true;
            name = "gitleaks";
            description = "Scan staged changes for secrets/PII before they can be committed";
            entry = "${pkgs.gitleaks}/bin/gitleaks git --pre-commit --staged --verbose --redact --config ${
              builtins.path {
                path = ../../.gitleaks.toml;
                name = "gitleaks.toml";
              }
            }";
            language = "system";
            pass_filenames = false;
          };

          pre-commit-hook-ensure-sops.enable = true;

          treefmt.enable = true;

          typos = {
            enable = true;
            settings.config = {
              default.extend-ignore-re = [
                # SSH public keys (ssh-rsa, ssh-ed25519, etc.)
                "ssh-[a-z0-9]+ [A-Za-z0-9+/=]+"
              ];
              files.extend-exclude = [
                "*.lock"
                "flake.lock"
                "secrets/**"
                ".sops.yaml"
                # Armored PGP keys
                "*.asc"
              ];
            };
          };
        };
      };

      checks =
        let
          darwinChecks = lib.mapAttrs' (name: cfg: {
            name = "darwin-${name}";
            value = cfg.system;
          }) self.darwinConfigurations;
          nixosForSystem = lib.filterAttrs (
            _: cfg: cfg.pkgs.stdenv.hostPlatform.system == system
          ) self.nixosConfigurations;
          nixosChecks = lib.mapAttrs' (name: cfg: {
            name = "nixos-${name}";
            value = cfg.config.system.build.toplevel;
          }) nixosForSystem;
          homesForSystem = lib.filterAttrs (
            _: cfg: cfg.pkgs.stdenv.hostPlatform.system == system
          ) self.homeConfigurations;
          homeChecks = lib.mapAttrs' (name: cfg: {
            name = "home-${name}";
            value = cfg.activationPackage;
          }) homesForSystem;
          packageChecks = lib.mapAttrs' (name: package: {
            name = "package-${name}";
            value = package;
          }) self'.packages;
        in
        lib.optionalAttrs pkgs.stdenv.hostPlatform.isDarwin darwinChecks
        // nixosChecks
        // homeChecks
        // packageChecks;
    };
}
