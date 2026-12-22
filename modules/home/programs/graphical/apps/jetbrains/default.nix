{
  config,
  lib,
  pkgs,
  inputs,

  ...
}:
let
  inherit (lib.gregnix) mkOpt;

  cfg = config.gregnix.programs.graphical.apps.jetbrains.claude-code-integration;

  llmAgents = inputs.llm-agents.packages.${pkgs.stdenv.hostPlatform.system};
  json = pkgs.formats.json { };
in
{
  options.gregnix.programs.graphical.apps.jetbrains.claude-code-integration = {
    enable = lib.mkEnableOption "Claude Code integration with JetBrains IDEs (ACP agent and IDE MCP servers)";
    mcpServers = mkOpt (lib.types.attrsOf lib.types.port) {
      clion = 64362;
      pycharm = 64562;
    } "IDE MCP server ports by entry name (IDE default: 64342 + 20 × product offset).";
  };

  config = lib.mkIf (cfg.enable && config.gregnix.programs.terminal.tools.claude-code.enable) {
    home.activation.jetbrainsAcpClaudeCode = lib.hm.dag.entryAfter [ "linkGeneration" ] (
      lib.hm.generators.mkImpureConfigMerger {
        inherit pkgs;
        format = "json";
        empty = "{}";
        path = "${config.home.homeDirectory}/.jetbrains/acp.json";
        staticSettings = json.generate "jetbrains-acp-claude-code.json" {
          agent_servers."Claude Code (nix)" = {
            command = lib.getExe llmAgents.claude-agent-acp;
            use_idea_mcp = true;
            use_custom_mcp = true;
          };
        };
        jqOperation = "$dynamic | .agent_servers += $static.agent_servers";
      }
    );

    gregnix.programs.terminal.tools.claude-code.mcpServers = lib.mapAttrs (_: port: {
      type = "http";
      url = "http://127.0.0.1:${toString port}/stream";
    }) cfg.mcpServers;
  };
}
