# Your Codex configuration, passed to mkCodex (lib/mk-codex.nix): the
# settings of ~/nixos/modules/home/codex.nix. Every attribute is optional;
# an empty set gives plain codex.
{ pkgs, ... }:
let
  inherit (pkgs) lib;

  modelDefaults = {
    model = "gpt-6.2-astra";
    model_reasoning_effort = "xhigh";
  };

  # Same shape as [mcp_servers] in config.toml. Not in your NixOS config;
  # add it to the list below to give Codex the Radius server too.
  # mcpDefaults = {
  #   mcp_servers.radius = {
  #     url = "https://radius.pi.dev/mcp";
  #     bearer_token_env_var = "RADIUS_API_KEY";
  #   };
  # };
in
{
  # Deep-merged in order. Any config.toml key works here: each value is
  # passed as a -c override, over ~/.codex/config.toml.
  settings = lib.foldl' lib.recursiveUpdate { } [
    modelDefaults
  ];

  # Exported before codex starts. Values are taken literally.
  env = { };

  # Uncomment for a profile fully separate from ~/.codex (own login,
  # history and config.toml). Expanded by the shell, so $HOME works.
  # configDir = "$HOME/.local/share/codex-nix";

  # Put on PATH for codex, its MCP servers and hooks.
  runtimeInputs = [ ];

  # Any other flags, placed before your own arguments.
  extraArgs = [ ];
}
