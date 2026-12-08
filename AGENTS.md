# agent-flakes

One Nix flake that packages three coding agents, each with its owner's
configuration baked in at build time:

```sh
nix run github:thehumanworks/agent-flakes#claude   # Claude Code
nix run github:thehumanworks/agent-flakes#pi       # pi
nix run github:thehumanworks/agent-flakes#codex    # Codex
nix run .#pi -- --help                             # from a checkout; args after --
```

Each package is the upstream agent from `numtide/llm-agents.nix`, wrapped by a
script that hands it the configuration on its command line or in a directory of
its own. A wrapper never writes into the agent's usual home (`~/.claude`,
`~/.pi/agent`, `~/.codex`), so it runs beside a normally installed agent.

## Layout

```
flake.nix                     inputs, lib.<system>.mk{Claude,Pi,Codex}, packages.<system>.{claude,pi,codex}
flake.lock                    the one lock for all three agents
<agent>/config.nix            the configuration: edit this to change what an agent does
<agent>/lib/mk-<agent>.nix    the wrapper: turns config.nix's attributes into flags, files and variables
pi/pi-opentelemetry-lock.json npm lock for the pi telemetry extension's dependencies
```

Each `mk-<agent>.nix` begins with a table of what every attribute becomes. Read
it before changing a wrapper or adding an attribute to a config.

| Agent  | How the configuration reaches it |
|--------|----------------------------------|
| claude | `--settings=<json>`, `--mcp-config=<json>`, `--plugin-dir`, `--append-system-prompt`. User settings in `~/.claude` still load underneath; the flag's settings win. `configDir` (`CLAUDE_CONFIG_DIR`) gives it a fully separate profile. |
| codex  | One `-c key=<TOML>` per value, over `~/.codex/config.toml`. A nested table becomes one `-c` per value, so it merges; a table with a key a dotted path can't spell (one containing `.`) is passed whole, inline, and replaces that table. `configDir` sets `CODEX_HOME`. |
| pi     | pi has no settings flag, so the wrapper links `settings.json`, `models.json`, `mcp.json` and `files` into its own agent directory (`$HOME/.local/share/pi-nix`, `PI_CODING_AGENT_DIR`) on every start and removes links it made for files no longer declared. pi writes its logins and sessions there, so they are separate from `~/.pi/agent`. |

## Conventions

- Settings are grouped by purpose, one `let` binding per group (`modelDefaults`,
  `tuiDefaults`, ...), joined with `lib.foldl' lib.recursiveUpdate { }`. There is
  no module system here, so not `lib.mkMerge` (it would end up in the JSON as
  `{"_type":"merge",...}`). A later group's list replaces an earlier one's.
- Comments explain why; the code says what. Keep the attribute tables at the top
  of each wrapper true.
- Claude flags use `--flag=value`: `--mcp-config` takes several values and
  would swallow the user's next argument.
- No secret goes into the repo or the Nix store (both are public). Secrets come
  from the environment at run time: `LOGFIRE_TOKEN` (telemetry),
  `RADIUS_API_KEY` (the Radius MCP server), provider API keys.
- Format with `nix fmt`. New files must be `git add`ed before Nix sees them: a
  flake only reads tracked files.

## Telemetry

Claude Code and pi send traces, metrics and logs to Pydantic Logfire (EU),
prompts and tool output included, but only when `LOGFIRE_TOKEN` is set;
otherwise they run without it. Claude reads the token through
`otelHeadersHelper`; pi's extension (`@desek/pi-opentelemetry`) reads only
environment variables, so pi's `preExec` exports them. Codex has no telemetry.

## pi packages

pi loads a local path in place and installs nothing for it, so every pi package
is pinned and unpacked by Nix (`fetchPiPackage` in `pi/config.nix`), together
with any npm package it imports. `integrity` is
`npm view <name>@<version> dist.integrity`. The telemetry extension imports
many packages, so it is built with `buildNpmPackage` from
`pi/pi-opentelemetry-lock.json`; `pi/config.nix` explains how to update it.
Never bundle a second copy of `@earendil-works/pi-*`: pi provides those.

## Where the configuration comes from

The configs mirror the owner's NixOS and Home Manager setup
(`github:nothumancode/nixos`: `modules/home/claude.nix`, `pi.nix`, `codex.nix`
and `agent-telemetry`). When asked to sync, carry over settings, not the Home
Manager mechanics, and keep this flake self-contained: no fnox, no paths under
`$HOME` other than the agent's own directory.

## Check a change

```sh
nix fmt
nix flake check --no-build --all-systems   # every system still evaluates
nix build .#claude .#pi .#codex            # builds what changed
nix run .#codex -- mcp list                # codex: shows the overrides took effect
nix run .#pi -- --help                     # pi: extensions load (errors print here)
```

`nix flake update` moves all three agents to the newest nixpkgs and
llm-agents. `cache.numtide.com` (key
`niks3.numtide.com-1:DTx8wZduET09hRmMtKdQDxNNthLQETkc/yaX7M4qK0g=`) serves the
agent packages; without it they build from source.
