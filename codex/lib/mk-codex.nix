# mkCodex: wrap codex with configuration baked in at build time.
#
# Codex takes any config.toml value on its command line (-c key=value, the
# value parsed as TOML), so the wrapper never writes into ~/.codex and never
# rewrites the package:
#
#   settings      -> -c <dotted.key>=<TOML>  (over ~/.codex/config.toml)
#   env           -> exported before exec    (literal values, not expanded)
#   configDir     -> CODEX_HOME              (shell-expanded, e.g. "$HOME/x")
#   runtimeInputs -> prepended to PATH       (tools for MCP servers, hooks, ...)
#   extraArgs     -> passed before the user's own arguments
#
# A nested table becomes one -c per value in it, so it merges with the same
# table in config.toml instead of replacing it. A table holding a key that a
# dotted path can't spell (one with a dot, say) is passed whole, inline.
{
  lib,
  writeShellScriptBin,
  codex,
}:

{
  name ? "codex",
  package ? codex,
  settings ? { },
  env ? { },
  configDir ? null,
  runtimeInputs ? [ ],
  extraArgs ? [ ],
}:

let
  isBareKey = key: builtins.match "[A-Za-z0-9_-]+" key != null;

  tomlKey = key: if isBareKey key then key else builtins.toJSON key;

  isTable = value: builtins.isAttrs value && !lib.isDerivation value;

  tomlValue =
    value:
    if isTable value then
      "{ ${
        lib.concatStringsSep ", " (lib.mapAttrsToList (key: v: "${tomlKey key} = ${tomlValue v}") value)
      } }"
    else if builtins.isList value then
      "[${lib.concatMapStringsSep ", " tomlValue value}]"
    else if builtins.isBool value then
      lib.boolToString value
    else if builtins.isInt value || builtins.isFloat value then
      toString value
    else
      builtins.toJSON "${value}";

  overrides =
    path: attrs:
    lib.concatLists (
      lib.mapAttrsToList (
        key: value:
        if isTable value && value != { } && lib.all isBareKey (builtins.attrNames value) then
          overrides (path ++ [ key ]) value
        else
          [ "${lib.concatStringsSep "." (path ++ [ key ])}=${tomlValue value}" ]
      ) attrs
    );

  args =
    lib.concatMap (override: [
      "-c"
      override
    ]) (overrides [ ] settings)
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
      export CODEX_HOME="${configDir}"
      mkdir -p "$CODEX_HOME"
    ''}
    exec ${package}/bin/codex ${lib.escapeShellArgs args} "$@"
  '';
in
wrapper.overrideAttrs (old: {
  passthru = (old.passthru or { }) // {
    unwrapped = package;
  };
})
