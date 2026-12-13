{
  config,
  lib,
  pkgs,

  ...
}:
let
  inherit (lib)
    types
    mkEnableOption
    mkIf
    mkMerge
    attrValues
    filter
    mapAttrs'
    mapAttrsToList
    nameValuePair
    concatStringsSep
    concatMap
    partition
    optionalAttrs
    optionalString
    ;
  inherit (lib.gregnix) mkOpt;
  inherit (config.gregnix) user;

  cfg = config.gregnix.programs.terminal.tools.git;

  repoCache = lib.getExe pkgs.gregnix.git-repo-cache;

  hasSopsSecrets = config.sops.secrets != { };

  identityTemplateName = name: "git-identity-${name}";
  identityFileName = name: "git/identity-${name}";

  identityPath =
    name:
    if hasSopsSecrets then
      config.sops.templates.${identityTemplateName name}.path
    else
      "${config.xdg.configHome}/${identityFileName name}";

  identitiesPath =
    if hasSopsSecrets then
      config.sops.templates."git-identities".path
    else
      "${config.xdg.configHome}/git/identities";

  allowedSignersPath =
    if hasSopsSecrets then
      config.sops.templates."git-allowed-signers".path
    else
      "${config.xdg.configHome}/git/allowed-signers";

  identityContent =
    identity:
    lib.generators.toGitINI (
      lib.recursiveUpdate {
        user = {
          inherit (identity) email;
        }
        // optionalAttrs (identity.signingKey != "") {
          signingKey = "key::${identity.signingKey}";
        };
      } identity.settings
    );

  # For each identity's remotes, emit both the ssh (git@) and https
  # includeIf conditions pointing at that identity's rendered file.
  # Later includes win, so owner-scoped identities come last and override
  # an unscoped one for the same host.
  identitiesByScope = partition (identity: identity.owner != null) (
    mapAttrsToList (name: identity: identity // { inherit name; }) cfg.identities
  );

  identityIncludes = concatMap (
    identity:
    let
      path = identityPath identity.name;
      sshOwner = if identity.owner == null then "*" else identity.owner;
      httpsOwner = optionalString (identity.owner != null) "/${identity.owner}";
    in
    map (remote: ''
      [includeIf "hasconfig:remote.*.url:git@${remote}:${sshOwner}/**"]
        path = ${path}
      [includeIf "hasconfig:remote.*.url:https://${remote}${httpsOwner}/**"]
        path = ${path}
    '') identity.remotes
  ) (identitiesByScope.wrong ++ identitiesByScope.right);

  identitiesContent = concatStringsSep "\n" identityIncludes;

  allowedSignersContent = concatStringsSep "\n" (
    map (identity: "${identity.email} ${identity.signingKey}") (
      filter (identity: identity.signingKey != "") (attrValues cfg.identities)
    )
  );
in
{
  options.gregnix.programs.terminal.tools.git = {
    enable = mkEnableOption "Git";
    signByDefault = mkOpt types.bool true "Whether to sign commits by default.";
    userName = mkOpt types.str user.fullName "The name to configure git with.";
    signingAgent = mkOpt (types.nullOr types.str) null ''
      SSH agent socket path to export as `SSH_AUTH_SOCK` when git runs
      `ssh-keygen` for commit/tag signing (since `ssh-keygen -Y sign`
      ignores `ssh_config`'s `IdentityAgent`). Supports shell variable
      expansion such as `''${XDG_RUNTIME_DIR}` or `$HOME`.
    '';

    identities = mkOpt (types.attrsOf (
      types.submodule {
        options = {
          remotes = mkOpt (types.listOf types.str) [ ] ''
            Remote hostnames to apply this identity to. Both the ssh
            (git@host) and https (https://host) forms are matched
            automatically via includeIf.
          '';
          owner = mkOpt (types.nullOr types.str) null ''
            Restrict this identity to one owner's (user or org)
            repositories on `remotes`. Takes precedence over identities
            without an owner for the same host. Matching is
            case-sensitive.
          '';
          email = mkOpt types.str "" "The `user.email` to use for this identity.";
          signingKey = mkOpt types.str "" ''
            The raw SSH public key (e.g. `ecdsa-sha2-nistp256 AAAA...`, no
            comment) used to sign as this identity. Used both for
            `user.signingKey` (prefixed with `key::`) and for this
            identity's line in the shared allowed-signers file.
          '';
          settings = mkOpt (types.attrsOf types.anything) { } ''
            Extra git config for this identity's repositories, rendered
            with `lib.generators.toGitINI` into its included file.
          '';
        };
      }
    )) { } "Per-remote git identities, applied via includeIf based on the remote URL.";

    repoCache.enable = mkEnableOption ''
      git-repo-cache: one store per machine of bare repos, keyed by upstream
      URL, in `~/.local/share/git-repo-cache` (`$GIT_REPO_CACHE`). Repos opt
      in with `git-repo-cache adopt <path>` or `git-repo-cache clone <url>`;
      they, their worktrees and their submodules then borrow objects from
      the store. Sets a global `post-checkout` hook that checks out a new
      worktree's submodules from the store (it does nothing in other repos),
      and a daily job that fetches the store and runs its maintenance
    '';
  };

  config = mkIf cfg.enable (mkMerge [
    {
      programs.delta = {
        enable = true;
        enableGitIntegration = true;

        options = {
          dark = true;
          line-numbers = true;
          navigate = true;
          side-by-side = true;
        };
      };

      # Not wired up as the default git diff viewer (delta is); invoke on
      # demand via the `difft` alias below.
      programs.difftastic.enable = true;

      programs.git = {
        enable = true;

        ignores = [
          "*~"
          "*.swp"
          ".DS_Store"
          # Claude Code's per-user project settings and memory.
          "/.claude/settings.local.json"
          "CLAUDE.local.md"
        ];

        lfs.enable = true;

        settings = {
          alias.difft = "-c diff.external=difft diff";

          # Changed-path Bloom filters in commit graphs, for faster
          # `log -- <path>` and `blame`. Version 2 (git 2.46+) fixes the hash
          # for non-ASCII paths; older git skips filters it can't read.
          commitGraph = {
            changedPaths = true;
            changedPathsVersion = 2;
          };

          init.defaultBranch = "main";

          # Find delta bases among the versions of each path first (git 2.51+;
          # 2.51.1 fixed lost objects in `repack --path-walk`).
          pack.usePathWalk = true;

          pull.rebase = true;

          push = {
            autoSetupRemote = true;
            default = "current";
          };

          rerere.enabled = true;

          user.name = cfg.userName;
        };

        signing = {
          format = "ssh";
          inherit (cfg) signByDefault;
        };
      };
    }

    (mkIf (cfg.signingAgent != null) (
      let
        # `ssh-keygen -Y sign` ignores ssh_config's `IdentityAgent` and
        # only reads `SSH_AUTH_SOCK`. Wrap it so commit/tag signing uses
        # the configured agent socket even when `SSH_AUTH_SOCK` is unset
        # or points elsewhere.
        signingProgram = pkgs.writeShellApplication {
          name = "git-ssh-keygen";
          runtimeInputs = [ pkgs.openssh ];
          text = concatStringsSep "\n" (
            lib.optional (lib.hasInfix "XDG_RUNTIME_DIR" cfg.signingAgent) '': "''${XDG_RUNTIME_DIR:=/run/user/$EUID}"''
            ++ [
              ''export SSH_AUTH_SOCK="${cfg.signingAgent}"''
              ''exec ssh-keygen "$@"''
            ]
          );
        };
      in
      {
        programs.git.signing.signer = lib.getExe signingProgram;
      }
    ))

    (mkIf (cfg.identities != { }) (mkMerge [
      (mkIf hasSopsSecrets {
        sops.templates =
          mapAttrs' (
            name: identity:
            nameValuePair (identityTemplateName name) {
              content = identityContent identity;
            }
          ) cfg.identities
          // {
            "git-identities".content = identitiesContent;
            # `gpg.ssh.allowedSignersFile` format: "<principal> <key-type> <key>".
            "git-allowed-signers".content = allowedSignersContent;
          };
      })
      (mkIf (!hasSopsSecrets) {
        # sops-nix home-manager only materializes `sops.templates` when
        # `sops.secrets != {}`, so hosts without sops secrets fall back to
        # `xdg.configFile`.
        xdg.configFile =
          mapAttrs' (
            name: identity:
            nameValuePair (identityFileName name) {
              text = identityContent identity;
            }
          ) cfg.identities
          // {
            "git/identities".text = identitiesContent;
            # `gpg.ssh.allowedSignersFile` format: "<principal> <key-type> <key>".
            "git/allowed-signers".text = allowedSignersContent;
          };
      })
      {
        programs.git = {
          includes = [ { path = identitiesPath; } ];
          settings.gpg.ssh.allowedSignersFile = allowedSignersPath;
        };
      }
    ]))

    (mkIf cfg.repoCache.enable {
      home.packages = [ pkgs.gregnix.git-repo-cache ];

      # Git appends the hook's arguments to the command line.
      programs.git.settings.hook.git-repo-cache = {
        event = "post-checkout";
        command = "${repoCache} post-checkout";
      };

      launchd.agents.git-repo-cache = mkIf pkgs.stdenv.hostPlatform.isDarwin {
        enable = true;
        config = {
          ProgramArguments = [
            repoCache
            "daily"
          ];
          StartCalendarInterval = [
            {
              Hour = 4;
              Minute = 30;
            }
          ];
          ProcessType = "Background";
          LowPriorityIO = true;
          Nice = 10;
        };
      };

      systemd.user = mkIf pkgs.stdenv.hostPlatform.isLinux {
        services.git-repo-cache = {
          Unit.Description = "Fetch and maintain the git repo cache";
          Service = {
            Type = "oneshot";
            ExecStart = "${repoCache} daily";
            Nice = 10;
            IOSchedulingClass = "idle";
          };
        };
        timers.git-repo-cache = {
          Unit.Description = "Fetch and maintain the git repo cache daily";
          Timer = {
            OnCalendar = "daily";
            Persistent = true;
            RandomizedDelaySec = "30min";
          };
          Install.WantedBy = [ "timers.target" ];
        };
      };
    })
  ]);
}
