{
  description = "Lean 4 Lake starter using artagon/formal-nix (interactive elan and hermetic nixpkgs lanes)";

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
        default = formal-nix.devShells.${system}.lean;
        hermetic = formal-nix.devShells.${system}.lean-hermetic;
      });
    };
}
