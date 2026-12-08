# mkPi: wrap pi with configuration baked in at build time.
#
# pi has no --settings flag: it reads settings.json, models.json, mcp.json
# and its extensions' own files (open-tui.json) from one directory, its
# agent directory. So the wrapper gives pi a directory of its own, never
# ~/.pi/agent, and links the generated files into it on every start. pi
# keeps writing its logins (auth.json) and sessions there as usual; the
# linked files are read-only, as with Home Manager's default.
#
#   settings      -> <agentDir>/settings.json
#   models        -> <agentDir>/models.json
#   mcpServers    -> <agentDir>/mcp.json
#   files         -> <agentDir>/<name>     (a path, or a value written as JSON)
#   env           -> exported before exec  (literal values, not expanded)
#   preExec       -> shell run before exec (e.g. to export a secret at runtime)
#   agentDir      -> PI_CODING_AGENT_DIR   (shell-expanded, e.g. "$HOME/x")
#   runtimeInputs -> prepended to PATH     (tools for extensions, MCP servers, ...)
#   extraArgs     -> passed before the user's own arguments
#
# Links this wrapper made earlier for a file no longer declared are removed;
# anything else in the directory is left alone.
{
  lib,
  runCommand,
  writeShellScriptBin,
  writeText,
  pi,
}:

{
  name ? "pi",
  package ? pi,
  settings ? { },
  models ? { },
  mcpServers ? { },
  files ? { },
  env ? { },
  preExec ? "",
  agentDir ? "$HOME/.local/share/${name}-nix",
  runtimeInputs ? [ ],
  extraArgs ? [ ],
}:

let
  toJSONFile = file: value: writeText file (builtins.toJSON value);

  declaredFiles =
    lib.optionalAttrs (settings != { }) { "settings.json" = settings; }
    // lib.optionalAttrs (models != { }) { "models.json" = models; }
    // lib.optionalAttrs (mcpServers != { }) { "mcp.json" = { inherit mcpServers; }; }
    // files;

  fileSource =
    file: value:
    if builtins.isPath value || lib.isDerivation value then value else toJSONFile file value;

  agentFiles = runCommand "${name}-agent-files" { } ''
    mkdir $out
    ${lib.concatStrings (
      lib.mapAttrsToList (file: value: ''
        ln -s ${fileSource file value} $out/${lib.escapeShellArg file}
      '') declaredFiles
    )}
  '';

  wrapper = writeShellScriptBin name ''
    set -e
    ${lib.optionalString (runtimeInputs != [ ]) ''
      export PATH=${lib.escapeShellArg (lib.makeBinPath runtimeInputs)}''${PATH:+:$PATH}
    ''}
    ${lib.concatStrings (
      lib.mapAttrsToList (key: value: ''
        export ${key}=${lib.escapeShellArg (toString value)}
      '') env
    )}
    ${preExec}

    agent_dir="${agentDir}"
    mkdir -p "$agent_dir"
    chmod 700 "$agent_dir"
    for link in "$agent_dir"/*; do
      [ -L "$link" ] || continue
      case "$(readlink "$link")" in
        /nix/store/*-${name}-agent-files/*)
          [ -e "${agentFiles}/''${link##*/}" ] || rm -f "$link"
          ;;
      esac
    done
    ${lib.concatStrings (
      map (file: ''
        ln -sfn ${agentFiles}/${lib.escapeShellArg file} "$agent_dir"/${lib.escapeShellArg file}
      '') (builtins.attrNames declaredFiles)
    )}
    export PI_CODING_AGENT_DIR="$agent_dir"

    exec ${package}/bin/pi ${lib.escapeShellArgs extraArgs} "$@"
  '';
in
wrapper.overrideAttrs (old: {
  passthru = (old.passthru or { }) // {
    unwrapped = package;
    inherit agentFiles;
  };
})
