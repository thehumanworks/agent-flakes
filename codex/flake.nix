{
  description = "Self contained codex";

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
            mkCodex = pkgs.callPackage ./lib/mk-codex.nix { inherit (agents) codex; };
          }
        ) llm-agents.packages;
    in
    {
      # For other flakes: inputs.codex.lib.${system}.mkCodex { settings = ...; }
      lib = eachSystem ({ mkCodex, ... }: { inherit mkCodex; });

      packages = eachSystem (
        { pkgs, mkCodex }:
        rec {
          codex = mkCodex (import ./config.nix { inherit pkgs; });
          default = codex;
        }
      );
    };
}
