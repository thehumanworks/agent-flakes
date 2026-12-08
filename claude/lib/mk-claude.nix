# mkClaude: wrap claude-code with configuration baked in at build time.
#
# Every option maps onto a mechanism Claude Code already has, so the
# wrapper never writes into ~/.claude and never rewrites the package:
#
#   settings      -> --settings=<json>        (overrides user/project settings)
#   mcpServers    -> --mcp-config=<json>
#   plugins       -> --plugin-dir=<dir>       (Claude plugin layout, one per entry)
#   skills        -> --plugin-dir=<generated> (one plugin holding every skill)
#   systemPrompt  -> --append-system-prompt=<text>
#   env           -> exported before exec     (literal values, not expanded)
#   configDir     -> CLAUDE_CONFIG_DIR        (shell-expanded, e.g. "$HOME/x")
#   runtimeInputs -> prepended to PATH        (tools for hooks, MCP servers, ...)
#   extraArgs     -> passed before the user's own arguments
#
# Flags are passed in --flag=value form: --mcp-config is variadic, and the
# space-separated form would swallow the user's next argument (a subcommand
# or a prompt) as a second config file.
#
# The result keeps meta.mainProgram = "claude", so it also works as the
# `harness` of agent-pkgs' mkAgentStack: that adds its plugins, this
# wrapper adds everything else.
{
  lib,
  runCommand,
  writeShellScriptBin,
  writeText,
  claude-code,
}:

{
  name ? "claude",
  package ? claude-code,
  settings ? { },
  mcpServers ? { },
  plugins ? [ ],
  skills ? { },
  systemPrompt ? null,
  env ? { },
  configDir ? null,
  runtimeInputs ? [ ],
  extraArgs ? [ ],
}:

let
  toJSONFile = file: value: writeText file (builtins.toJSON value);

  # Skills only load from plugins (or ~/.claude/skills, which a wrapper
  # must not touch), so they are gathered into one generated plugin.
  # In Claude they appear as /<name>:<skill>.
  skillsPlugin = runCommand "${name}-skills" { } ''
    mkdir -p $out/.claude-plugin $out/skills
    cp ${toJSONFile "plugin.json" { inherit name; }} $out/.claude-plugin/plugin.json
    ${lib.concatStrings (
      lib.mapAttrsToList (skill: src: ''
        ln -s ${src} $out/skills/${lib.escapeShellArg skill}
      '') skills
    )}
  '';

  args =
    lib.optional (settings != { }) "--settings=${toJSONFile "settings.json" settings}"
    ++ lib.optional (mcpServers != { }) "--mcp-config=${toJSONFile "mcp.json" { inherit mcpServers; }}"
    ++ map (dir: "--plugin-dir=${dir}") (plugins ++ lib.optional (skills != { }) skillsPlugin)
    ++ lib.optional (systemPrompt != null) "--append-system-prompt=${systemPrompt}"
    ++ extraArgs;

  wrapper = writeShellScriptBin name ''
    ${lib.optionalString (runtimeInputs != [ ]) ''
      export PATH=${lib.escapeShellArg (lib.makeBinPath runtimeInputs)}''${PATH:+:$PATH}
    ''}
    ${lib.concatStrings (
      lib.mapAttrsToList (key: value: ''
        export ${key}=${lib.escapeShellArg (toString value)}
      '') env
    )}
    ${lib.optionalString (configDir != null) ''
      export CLAUDE_CONFIG_DIR="${configDir}"
    ''}
    exec ${lib.getExe package} ${lib.escapeShellArgs args} "$@"
  '';
in
wrapper.overrideAttrs (old: {
  passthru = (old.passthru or { }) // {
    unwrapped = package;
  };
})
