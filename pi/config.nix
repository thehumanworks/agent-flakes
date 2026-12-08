# Your pi configuration, passed to mkPi (lib/mk-pi.nix): the settings of
# ~/nixos/modules/home/pi.nix, plus its Logfire telemetry from
# ~/nixos/modules/home/agent-telemetry. Every attribute is optional.
{ pkgs, agent-skills, ... }:
let
  inherit (pkgs) lib;

  npmBaseName = name: lib.last (lib.splitString "/" name);

  fetchNpmTarball =
    {
      name,
      version,
      integrity,
    }:
    pkgs.fetchurl {
      url = "https://registry.npmjs.org/${name}/-/${npmBaseName name}-${version}.tgz";
      hash = integrity;
    };

  # pi loads a local path in place and installs nothing for it, so a
  # package's own imports are unpacked into its node_modules here.
  # integrity: `npm view <name>@<version> dist.integrity`.
  fetchPiPackage =
    {
      name,
      version,
      integrity,
      dependencies ? [ ],
    }:
    let
      unpackDependency = dependency: ''
        mkdir -p $out/node_modules/${dependency.name}
        tar -xzf ${fetchNpmTarball dependency} -C $out/node_modules/${dependency.name} --strip-components=1
      '';
    in
    pkgs.runCommand "pi-package-${npmBaseName name}-${version}" { } ''
      mkdir $out
      tar -xzf ${fetchNpmTarball { inherit name version integrity; }} -C $out --strip-components=1
      ${lib.concatMapStrings unpackDependency dependencies}
    '';

  pinnedPiPackages = map fetchPiPackage [
    {
      name = "pi-open-tui";
      version = "0.4.10";
      integrity = "sha512-feKaxcrfnVlAI0a6nU3NexBTEdE29pCmrDFv4c5JUhC+GZ20iGcR4d3X/MV72SuCUsQyNjYpegDQaNq17QrfTQ==";
      dependencies = [
        {
          name = "diff";
          version = "9.0.0";
          integrity = "sha512-svtcdpS8CgJyqAjEQIXdb3OjhFVVYjzGAPO8WGCmRbrml64SPw/jJD4GoE98aR7r25A0XcgrK3F02yw9R/vhQw==";
        }
      ];
    }
    {
      name = "@nothumanwork/pi-worktree";
      version = "0.1.0";
      integrity = "sha512-//SQujyV5Ukt6FQ1PmTqjXJi05PyvyEY3BHpkpF7/6/Jc170P1auMcAdGY9Fy6kzsumFZRFFpSglQlhsiV+Cag==";
    }
    {
      name = "@nothumanwork/pi-idle-compaction";
      version = "0.1.0";
      integrity = "sha512-BSbpdZUa4PKEdsndDDlY9Wj8FVA8EZ6Fv+5XHrME3kC18nrrTH4LC3tfX1ViPDt1GWDSdseN2fz0dsCCxC3aYg==";
    }
    {
      name = "@nothumanwork/pi-context-management";
      version = "0.1.1";
      integrity = "sha512-iTOJ31Lw5RYa8/zBiJurFtYA03wjJRlNz8gCtQ0NJOWZZflTaaT1KPU1pizaFKTM5eqjpXLuNFyT+kCX3IYcpA==";
    }
  ];

  # The OpenTelemetry extension imports a tree of npm packages, so it is
  # built from the lock next to this file. The lock leaves out its
  # devDependency on pi itself: a second copy breaks pi's module mapping.
  # To update: delete devDependencies from the new package.json, run
  # `npm install --package-lock-only --ignore-scripts` next to it, copy the
  # lock here, change version and hash, and set npmDepsHash from
  # `nix run nixpkgs#prefetch-npm-deps -- pi-opentelemetry-lock.json`.
  piOpentelemetryVersion = "0.1.1";
  piOpentelemetry = pkgs.buildNpmPackage {
    pname = "pi-opentelemetry";
    version = piOpentelemetryVersion;
    src = pkgs.fetchurl {
      url = "https://registry.npmjs.org/@desek/pi-opentelemetry/-/pi-opentelemetry-${piOpentelemetryVersion}.tgz";
      hash = "sha512-JV2Nq47N93b56QlSKdB9WCeSn+turReQE5qYecTXgbJhbvKK34/YYIeRYh49ZhYOf0Rf/IScdMyvUoN43dmWZA==";
    };
    postPatch = ''
      ${lib.getExe pkgs.jq} 'del(.devDependencies)' package.json > package.json.new
      mv package.json.new package.json
      cp ${./pi-opentelemetry-lock.json} package-lock.json
    '';
    npmDepsHash = "sha256-52xkZ1GU6b33KjolsMir1BtMyWEvhk4OX9o8dRjuKTs=";
    dontNpmBuild = true;
  };

  modelDefaults = {
    defaultModel = "gpt-6.2-astra";
    defaultProvider = "openai";
    defaultThinkingLevel = "xhigh";
    enabledModels = [
      "openai/gpt-6.2-sol"
      "openai/gpt-6.2-astra"
      "openai/gpt-6.1-terra"
      "openrouter/anthropic/claude-opus-5.5"
      "openrouter/anthropic/claude-sonnet-5.5"
      "openrouter/anthropic/claude-haiku-5.5"
      "openrouter/anthropic/claude-fable-5.2"
      "radius/recursive/flint"
      "radius/glm-5.3-flash"
      "radius/gemini-4-neon"
    ];
    modelThinkingLevels = {
      "openrouter/anthropic/claude-fable-5.2" = "medium";
      "radius/glm-5.3-flash" = "max";
      "radius/gemini-4-neon" = "high";
    };
  };

  behaviourDefaults = {
    transport = "auto";
    defaultProjectTrust = "always";
    defaultTools = [ "+codemode" ];
    enableInstallTelemetry = false;
  };

  tuiDefaults = {
    quietStartup = true;
    collapseChangelog = true;
    hideThinkingBlock = true;
    showCacheMissNotices = true;
    terminal.showTerminalProgress = true;
  };

  extensionDefaults = {
    packages = map toString pinnedPiPackages ++ [
      "${piOpentelemetry}/lib/node_modules/@desek/pi-opentelemetry"
    ];
    skills = [
      "${agent-skills}/skills"
      "${agent-skills}/plugins"
    ];
  };

  compactionDefaults = {
    compaction.enabled = false;
    idleCompaction = {
      enabled = true;
      tokenThreshold = 200000;
      idleMinutes = 5;
    };
  };

  # pi-opentelemetry reads its configuration only from the environment and
  # has no header helper, so preExec exports it with the token, and only
  # when LOGFIRE_TOKEN is set: without it the extension stays off instead
  # of probing for a local collector. Logfire wants the bare write token.
  # It sends OTLP as JSON whatever the protocol says; Logfire decodes it.
  # Commands pi runs inherit these variables.
  otlpToLogfire = {
    PI_OTEL_ENABLE = "1";
    OTEL_TRACES_EXPORTER = "otlp";
    OTEL_METRICS_EXPORTER = "otlp";
    OTEL_LOGS_EXPORTER = "otlp";
    OTEL_EXPORTER_OTLP_PROTOCOL = "http/protobuf";
    OTEL_EXPORTER_OTLP_ENDPOINT = "https://logfire-eu.pydantic.dev";
    OTEL_LOG_USER_PROMPTS = "1";
    OTEL_LOG_ASSISTANT_RESPONSES = "1";
    OTEL_LOG_TOOL_DETAILS = "1";
    OTEL_LOG_TOOL_CONTENT = "1";
  };
in
{
  # Deep-merged in order; a later group's list replaces an earlier one's.
  settings = lib.foldl' lib.recursiveUpdate { } [
    modelDefaults
    behaviourDefaults
    tuiDefaults
    extensionDefaults
    compactionDefaults
  ];

  models = {
    "$schema" = "https://pi.dev/schemas/models.schema.json";
    providers = {
      openai.modelOverrides = {
        "gpt-6.2-astra".contextWindow = 272000;
        "gpt-6.2-sol".contextWindow = 272000;
      };
      openrouter.modelOverrides = {
        "anthropic/claude-opus-5.5".contextWindow = 272000;
        "anthropic/claude-sonnet-5.5".contextWindow = 272000;
        "anthropic/claude-haiku-5.5".contextWindow = 272000;
        "anthropic/claude-fable-5.2".contextWindow = 272000;
      };
      radius.modelOverrides = {
        "gemini-4-neon".contextWindow = 272000;
      };
    };
  };

  # Signs in through pi's radius provider: a stored `/login radius`,
  # otherwise RADIUS_API_KEY.
  mcpServers = {
    radius = {
      url = "https://radius.pi.dev/mcp";
      type = "http";
      auth.provider = "radius";
    };
  };

  # Other files of the agent directory: a path, or a value written as JSON.
  files."open-tui.json" = {
    enabled = true;
    header = true;
    inlineFooter = true;
    copyButtons = true;
    settingsLanguage = "en";
    cursorStyle = "block";
    icons.mode = "unicode";
    footerSegments = {
      cwd = true;
      hostname = false;
      sessionName = false;
      gitBranch = true;
      gitStatus = true;
      gitCommit = false;
      runtime = true;
      context = true;
      contextBar = true;
      tokens = true;
      cost = true;
      liveTps = true;
      extensionSegments = true;
      extensionStatuses = true;
      capitalizeProviderName = true;
      nerdIconSpacing = false;
    };
    telemetry = {
      enabled = false;
      tps = true;
      ttft = true;
      duration = true;
      tokens = true;
      stalls = true;
      cost = true;
    };
    toolView = {
      mode = "compact";
      extensionTools = true;
      exclude = [ ];
    };
  };

  preExec = ''
    if [ -n "''${LOGFIRE_TOKEN:-}" ]; then
      ${lib.concatLines (
        lib.mapAttrsToList (key: value: "export ${key}=${lib.escapeShellArg value}") otlpToLogfire
      )}
      export OTEL_EXPORTER_OTLP_HEADERS="Authorization=$LOGFIRE_TOKEN"
    else
      echo "pi: LOGFIRE_TOKEN is not set, starting without telemetry" >&2
      export PI_OTEL_ENABLE=0
    fi
  '';

  # Exported before pi starts. Values are taken literally.
  env = { };

  # pi's own directory for these files, its logins and its sessions (not
  # ~/.pi/agent, which Home Manager manages). Expanded by the shell.
  # agentDir = "$HOME/.local/share/pi-nix";

  # Put on PATH for pi, its extensions and MCP servers.
  runtimeInputs = [ ];

  # Any other flags, placed before your own arguments.
  extraArgs = [ ];
}
