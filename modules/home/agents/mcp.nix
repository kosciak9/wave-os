{ lib, ... }:
{
  options.programs.agents = {
    mcpServers = lib.mkOption {
      type = with lib.types; attrsOf (nonEmptyListOf str);
      default = { };
      description = "Local stdio MCP servers registered for OpenCode, as commands.";
    };

    mcpGatewayURL = lib.mkOption {
      type = lib.types.str;
      default = "https://kosciak.mcps.alergeek.me/servers";
      description = "The MCP gate of the AV config panel, which serves the person's MCP servers at <url>/<name> to computers holding one of their device tokens (sops mcp-gateway/api-key).";
    };

    mcpGatewayServers = lib.mkOption {
      type = with lib.types; listOf (strMatching "[a-zA-Z0-9_-]+");
      default = [ ];
      description = "Names of MCP servers in the AV config panel exposed globally to OpenCode with a gw- client prefix.";
    };
  };
}
