{
  description = "TLA+ and Quint formal specification starter using artagon/formal-nix";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    formal-nix = {
      url = "github:artagon/formal-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    {
      nixpkgs,
      formal-nix,
      ...
    }:
    let
      supportedSystems = [
        "aarch64-darwin"
        "aarch64-linux"
        "x86_64-linux"
      ];
      forAllSystems = nixpkgs.lib.genAttrs supportedSystems;
    in
    {
      devShells = forAllSystems (system: {
        default = formal-nix.devShells.${system}.tlaplus;
        proof = formal-nix.devShells.${system}.tlaplus-proof;
      });
    };
}
