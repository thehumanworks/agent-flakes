{
  description = "Self contained claude-code";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
  inputs.llm-agents.url = "github:numtide/llm-agents.nix";
  inputs.llm-agents.inputs.nixpkgs.follows = "nixpkgs";

  outputs =
    { nixpkgs, llm-agents, ... }:
    let
      # One entry per system llm-agents supports.
      eachSystem =
        f:
        builtins.mapAttrs (
          system: agents:
          let
            pkgs = nixpkgs.legacyPackages.${system};
          in
          f {
            inherit pkgs;
            mkClaude = pkgs.callPackage ./lib/mk-claude.nix { inherit (agents) claude-code; };
          }
        ) llm-agents.packages;
    in
    {
      # For other flakes: inputs.claude.lib.${system}.mkClaude { settings = ...; }
      lib = eachSystem ({ mkClaude, ... }: { inherit mkClaude; });

      packages = eachSystem (
        { pkgs, mkClaude }:
        rec {
          claude = mkClaude (import ./config.nix { inherit pkgs; });
          default = claude;
        }
      );
    };
}
