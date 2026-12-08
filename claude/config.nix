# Your Claude Code configuration, passed to mkClaude (lib/mk-claude.nix).
# Every attribute is optional; an empty set gives plain claude.
{ pkgs, ... }:
let
  inherit (pkgs) lib;

  modelDefaults = {
    model = "claude-opus-5-5";
    effortLevel = "xhigh";
    statusLine = {
      type = "command";
      command = "${pkgs.writeShellScript "statusline" ''echo "$PWD"''}";
    };
  };

  permissionDefaults = {
    permissions.defaultMode = "auto";
    skipDangerousModePermissionPrompt = true;
    workflowsEnabled = true;
    # Only read from managed settings, and only needed on Team/Enterprise.
    # What actually blocks channels is DISABLE_TELEMETRY (see env below).
    channelsEnabled = true;
    enableWorkflows = true;
  };

  behaviourDefaults = {
    awaySummaryEnabled = true;
    autoMemoryEnabled = true;
    outputStyle = "Default";
    attribution = false;
  };

  tuiDefaults = {
    tui = "fullscreen";
    theme = "auto";
    spinnerTipsEnabled = false;
    showThinkingSummaries = true;
    showTurnDuration = true;
    terminalProgressBarEnabled = true;
    copyOnSelect = true;
    autoScrollEnabled = true;
    bashEditDiffEnabled = true;
  };

  cachingDefaults = {
    promptCacheTtl = "1h";
    subagentPromptCacheTtl = "1h";
  };

  compactionDefaults = {
    autoCompactEnabled = true;
    autoCompactWindow = 400000;
    idleCompaction = true;
    precomputeCompactionEnabled = true;
  };

  # Prints the OTLP auth header for Logfire. The token never enters the
  # store: it comes from LOGFIRE_TOKEN in the environment claude starts in.
  # Logfire wants the bare write token, without "Bearer".
  logfireHeaders = pkgs.writeShellScript "logfire-otel-headers" ''
    if [ -z "''${LOGFIRE_TOKEN:-}" ]; then
      echo "LOGFIRE_TOKEN is not set: Claude Code telemetry is not exported" >&2
      exit 1
    fi
    exec ${lib.getExe pkgs.jq} -nc --arg token "$LOGFIRE_TOKEN" '{Authorization: $token}'
  '';

  # OpenTelemetry to Pydantic Logfire (EU), prompts, responses and tool
  # input/output included. Claude honours OTEL variables from a --settings
  # file (a project's .claude/settings.json can only turn them off).
  telemetryDefaults = {
    env = {
      CLAUDE_CODE_ENABLE_TELEMETRY = "1";
      # Traces need this as well as OTEL_TRACES_EXPORTER.
      CLAUDE_CODE_ENHANCED_TELEMETRY_BETA = "1";
      OTEL_TRACES_EXPORTER = "otlp";
      OTEL_METRICS_EXPORTER = "otlp";
      OTEL_LOGS_EXPORTER = "otlp";
      # otelHeadersHelper only applies to the HTTP protocols.
      OTEL_EXPORTER_OTLP_PROTOCOL = "http/protobuf";
      OTEL_EXPORTER_OTLP_ENDPOINT = "https://logfire-eu.pydantic.dev";
      OTEL_LOG_USER_PROMPTS = "1";
      OTEL_LOG_ASSISTANT_RESPONSES = "1";
      OTEL_LOG_TOOL_DETAILS = "1";
      OTEL_LOG_TOOL_CONTENT = "1";
      OTEL_RESOURCE_INCLUDE_HOST = "1";
      OTEL_METRICS_INCLUDE_REPOSITORY = "true";
    };
    # Run at start and every 29 minutes; if it fails, Claude warns once and
    # exports nothing.
    otelHeadersHelper = "${logfireHeaders}";
  };

  pluginDefaults = {
    extraKnownMarketplaces = {
      "claude-mods".source = {
        source = "git";
        url = "https://github.com/thehumanworks/claude-mods.git";
      };
      "nothumancode".source = {
        source = "git";
        url = "https://github.com/nothumancode/agents.git";
      };
    };
    enabledPlugins = {
      "turn-stats@claude-mods" = true;
      "images@nothumancode" = true;
    };
  };
in
{
  # Deep-merged in order. Not lib.mkMerge: outside the module system that
  # is never evaluated and ends up in the JSON as {"_type":"merge",...}.
  settings = lib.foldl' lib.recursiveUpdate { } [
    modelDefaults
    cachingDefaults
    compactionDefaults
    behaviourDefaults
    permissionDefaults
    tuiDefaults
    pluginDefaults
    telemetryDefaults
  ];

  # Same shape as the "mcpServers" object in .mcp.json.
  mcpServers = {
    radius = {
      type = "http";
      url = "https://radius.pi.dev/mcp";
      headers = {
        Authorization = "Bearer \${RADIUS_API_KEY}";
      };
    };
    # nixos = {
    #   command = "${pkgs.mcp-nixos}/bin/mcp-nixos";
    # };
  };

  # Each a directory containing .claude-plugin/plugin.json.
  plugins = [ ];

  # skill name -> directory holding its SKILL.md.
  skills = {
    # my-skill = ./skills/my-skill;
  };

  # Appended to Claude's system prompt every session.
  # systemPrompt = "Prefer Nix for anything reproducible.";

  # Exported before claude starts. Values are taken literally.
  env = {
    # Not DISABLE_TELEMETRY: it also stops feature flags loading, which
    # turns channels off ("--channels ignored ... not currently available").
    CLAUDE_CODE_IDLE_COMPACT_MIN_TOKENS = "150000";
  };

  # Uncomment for a profile fully separate from ~/.claude (own login,
  # history and settings). Expanded by the shell, so $HOME works.
  # configDir = "$HOME/.local/share/claude-nix";

  # Put on PATH for claude, its hooks and MCP servers.
  runtimeInputs = [ ];

  # Any other flags, placed before your own arguments.
  extraArgs = [
  ];
}
