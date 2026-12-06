{
  config,
  lib,
  pkgs,

  ...
}:
let
  inherit (lib) mkEnableOption mkIf types;
  inherit (lib.gregnix) mkOpt;

  cfg = config.gregnix.programs.terminal.tools.sonarqube;

  sonar = pkgs.gregnix.sonarqube-cli;
  secrets = pkgs.gregnix.sonar-secrets;
  agentPlugins = pkgs.gregnix.sonarqube-agent-plugins;

  agentPluginFiles =
    kind: names: suffix:
    lib.genAttrs names (name: "${agentPlugins}/share/sonarqube-agent-plugins/${kind}/${name}${suffix}");
  agentSkills = agentPluginFiles "skills" agentPlugins.skillNames "";

  mkSecretsHook = event: matcher: subcommand: {
    inherit event matcher;
    command = "${lib.getExe sonar} hook ${subcommand}";
    timeout = 60;
    replaces = [ "sonar-secrets" ];
  };

  # Scripts rather than command lines: git appends its hook arguments to
  # a command line, which `sonar hook git-pre-push` would scan as files.
  gitHooks = {
    sonar-secrets-pre-commit = {
      event = "pre-commit";
      command = "${pkgs.writeShellScript "sonar-secrets-pre-commit" ''
        exec ${lib.getExe sonar} hook git-pre-commit
      ''}";
    };
    sonar-secrets-pre-push = {
      event = "pre-push";
      command = "${pkgs.writeShellScript "sonar-secrets-pre-push" ''
        SONAR_PRE_PUSH_REMOTE_NAME="$1" exec ${lib.getExe sonar} hook git-pre-push
      ''}";
    };
  };
in
{
  options.gregnix.programs.terminal.tools.sonarqube = {
    enable = mkEnableOption ''
      the SonarQube CLI (`sonar`). sonar manages its own connection, and
      keeps its token in its secret store (the Keychain on Darwin, the
      Secret Service's default collection on Linux, e.g.
      `gregnix.services.oo7`). Log in with `sonar auth login --server <url>
      --with-token` (token on stdin)
    '';

    gitHookIdentities = mkOpt (types.listOf types.str) [ ] ''
      Names of `gregnix.programs.terminal.tools.git.identities` whose
      repositories get Sonar's secrets scan as config-defined `pre-commit`
      and `pre-push` hooks. They run before the repository's own hooks,
      which keep working; `git config hook.sonar-secrets-pre-commit.enabled
      false` turns one off in a single repository.
    '';

    settings =
      mkOpt (types.attrsOf (types.either types.bool types.str))
        {
          "telemetry.enabled" = false;
          "stats.enabled" = false;
        }
        ''
          CLI settings written to `~/.sonar/sonarqube-cli/cli-config.properties`
          (what `sonar config set` would otherwise manage). The file is a
          read-only store link, so `sonar config set` fails while this is
          non-empty. Defaults opt out of usage telemetry sent to SonarSource
          and of the local per-scan stats ledger.
        '';
  };

  config = mkIf cfg.enable {
    home.packages = [ sonar ];

    gregnix.programs.terminal.tools = {
      claude-code = {
        skills = agentSkills;
        agents = agentPluginFiles "agents" agentPlugins.agentNames ".md";
        # The hooks `sonar integrate` would install, minus the
        # `command -v sonar || exit 0` guard of its scripts. `replaces` drops
        # that command's own entries, should it ever be run.
        hooks = {
          sonar-secrets-pre-tool-use = mkSecretsHook "PreToolUse" "Read" "claude-pre-tool-use";
          sonar-secrets-prompt-submit = mkSecretsHook "UserPromptSubmit" "*" "claude-prompt-submit";
        };
      };
      devin = {
        skills = agentSkills;
        agents = agentPluginFiles "devin/agents" agentPlugins.agentNames ".md";
        hooks = {
          sonar-secrets-pre-tool-use = mkSecretsHook "PreToolUse" "^read$" "devin-pre-tool-use";
          sonar-secrets-prompt-submit = mkSecretsHook "UserPromptSubmit" "" "devin-prompt-submit";
        };
      };
      git.identities = lib.genAttrs cfg.gitHookIdentities (_: {
        settings.hook = gitHooks;
      });
    };

    home.file = {
      ".sonar/sonarqube-cli/cli-config.properties" = mkIf (cfg.settings != { }) {
        text = lib.generators.toKeyValue { } cfg.settings;
      };

      ".sonar/sonarqube-cli/bin/${secrets.cliBinaryName}" =
        mkIf (lib.meta.availableOn pkgs.stdenv.hostPlatform secrets)
          { source = lib.getExe secrets; };
    };
  };
}
