{
  description = "Multi-system Nix flake for Artagon formal verification toolchains, checks, and templates";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    lean4-nix = {
      url = "github:lenianiva/lean4-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    inputs@{
      self,
      nixpkgs,
      lean4-nix,
    }:
    let
      supportedSystems = [
        "aarch64-darwin"
        "aarch64-linux"
        "x86_64-linux"
      ];

      lib = nixpkgs.lib;
      hardening = import ./lib/hardening.nix { inherit lib; };
      discover = import ./lib/discover.nix { inherit lib; };

      formalLib = {
        inherit supportedSystems hardening discover;
      };

      forAllSystems = lib.genAttrs supportedSystems;

      allowedRestrictedNames = lib.unique (
        hardening.restrictedPackageNames ++ discover.discoverRestrictedNames ./restricted
      );

      overlays.default =
        final: prev:
        discover.discoverOverlayPackages {
          inherit
            final
            prev
            inputs
            hardening
            formalLib
            ;
          pkgsDir = ./pkgs;
        };

      mkPkgs =
        system:
        import nixpkgs {
          inherit system;
          overlays = [ overlays.default ];
          config = {
            allowUnfree = false;
          };
        };

      mkRestrictedPkgs =
        system:
        import nixpkgs {
          inherit system;
          overlays = [ overlays.default ];
          config = {
            allowUnfree = false;
            allowUnfreePredicate = pkg: builtins.elem (lib.getName pkg) allowedRestrictedNames;
          };
        };

      templates = discover.discoverTemplates ./templates;

      perSystem = forAllSystems (
        system:
        let
          pkgs = mkPkgs system;
          restrictedPkgs = mkRestrictedPkgs system;

          packages = discover.discoverPackages {
            inherit pkgs hardening;
            pkgsDir = ./pkgs;
          };

          devShells = discover.discoverDevShells {
            inherit
              pkgs
              system
              inputs
              hardening
              formalLib
              ;
            devshellsDir = ./devshells;
            formalPackages = packages;
          };

          restricted = discover.discoverRestricted {
            inherit
              restrictedPkgs
              system
              inputs
              hardening
              formalLib
              ;
            restrictedDir = ./restricted;
            formalPackages = packages;
          };

          checks = discover.discoverChecks {
            inherit
              pkgs
              system
              self
              inputs
              hardening
              formalLib
              ;
            checksDir = ./checks;
            formalPackages = packages;
            formalDevShells = devShells;
            formalTemplates = templates;
            formalRestricted = restricted;
            repoRoot = ./.;
          };
        in
        {
          inherit
            packages
            devShells
            checks
            ;
          legacyPackages = {
            inherit restricted;
          };
          formatter = pkgs.nixfmt-tree;
        }
      );
    in
    {
      lib = formalLib;
      inherit overlays templates;

      packages = forAllSystems (system: perSystem.${system}.packages);
      devShells = forAllSystems (system: perSystem.${system}.devShells);
      checks = forAllSystems (system: perSystem.${system}.checks);
      legacyPackages = forAllSystems (system: perSystem.${system}.legacyPackages);
      formatter = forAllSystems (system: perSystem.${system}.formatter);
    };
}
