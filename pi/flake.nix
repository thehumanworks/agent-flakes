{
  description = "Self contained pi coding agent";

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
          let
            pkgs = nixpkgs.legacyPackages.${system};
          in
          f {
            inherit pkgs;
            mkPi = pkgs.callPackage ./lib/mk-pi.nix { inherit (agents) pi; };
          }
        ) llm-agents.packages;
    in
    {
      # For other flakes: inputs.pi.lib.${system}.mkPi { settings = ...; }
      lib = eachSystem ({ mkPi, ... }: { inherit mkPi; });

      packages = eachSystem (
        { pkgs, mkPi }:
        rec {
          pi = mkPi (import ./config.nix { inherit pkgs agent-skills; });
          default = pi;
        }
      );
    };
}
