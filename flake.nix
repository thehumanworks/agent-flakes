{
  description = "Claude Code, pi and Codex with personal configuration baked in";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
  inputs.llm-agents.url = "github:numtide/llm-agents.nix";
  inputs.llm-agents.inputs.nixpkgs.follows = "nixpkgs";
  inputs.agent-skills.url = "github:nothumancode/agents";
  inputs.agent-skills.flake = false;

  outputs =
    {
      nixpkgs,
      llm-agents,
      agent-skills,
      ...
    }:
    let
      # One entry per system llm-agents supports.
      eachSystem =
        f:
        builtins.mapAttrs (
          system: agents:
          f {
            pkgs = nixpkgs.legacyPackages.${system};
            inherit agents;
          }
        ) llm-agents.packages;

      wrappers =
        { pkgs, agents }:
        {
          mkClaude = pkgs.callPackage ./claude/lib/mk-claude.nix { inherit (agents) claude-code; };
          mkPi = pkgs.callPackage ./pi/lib/mk-pi.nix { inherit (agents) pi; };
          mkCodex = pkgs.callPackage ./codex/lib/mk-codex.nix { inherit (agents) codex; };
        };
    in
    {
      # For other flakes: inputs.agent-flakes.lib.${system}.mkPi { settings = ...; }
      lib = eachSystem wrappers;

      packages = eachSystem (
        { pkgs, agents }:
        let
          inherit (wrappers { inherit pkgs agents; }) mkClaude mkPi mkCodex;
        in
        {
          claude = mkClaude (import ./claude/config.nix { inherit pkgs; });
          pi = mkPi (import ./pi/config.nix { inherit pkgs agent-skills; });
          codex = mkCodex (import ./codex/config.nix { inherit pkgs; });
        }
      );

      formatter = eachSystem ({ pkgs, ... }: pkgs.nixfmt-tree);
    };
}
