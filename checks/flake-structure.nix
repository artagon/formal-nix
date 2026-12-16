{
  pkgs,
  system,
  self,
  inputs,
  hardening,
  formalLib,
  formalPackages,
  formalDevShells,
  formalTemplates,
  formalRestricted,
  repoRoot,
}:

let
  lib = pkgs.lib;
  discover = formalLib.discover;

  hasNoHiddenNames = attrs: lib.all discover.isVisibleName (builtins.attrNames attrs);

  restrictedNames = builtins.attrNames formalRestricted;
  packageNames = builtins.attrNames formalPackages;
  discoveredCheckNames = builtins.attrNames (discover.discoverNixFiles (repoRoot + "/checks"));
  flakeNixText = builtins.readFile (repoRoot + "/flake.nix");
  overlayNames = builtins.attrNames (
    discover.discoverOverlayPackages {
      final = pkgs;
      prev = pkgs;
      pkgsDir = repoRoot + "/pkgs";
      inherit inputs hardening formalLib;
    }
  );

  noRestrictedIn =
    names:
    let
      allRestricted = lib.unique (hardening.restrictedPackageNames ++ restrictedNames);
    in
    lib.all (n: !(builtins.elem n allRestricted)) names;

  # Exercise auto-discovery end-to-end against synthetic fixtures under
  # `lib/test-fixtures/` without modifying `flake.nix`.
  fixturesRoot = repoRoot + "/lib/test-fixtures";

  fixtureOverlay =
    final: prev:
    discover.discoverOverlayPackages {
      inherit
        final
        prev
        inputs
        hardening
        formalLib
        ;
      pkgsDir = fixturesRoot + "/pkgs";
    };

  fixturePkgs = pkgs.extend fixtureOverlay;

  fixturePackages = discover.discoverPackages {
    pkgs = fixturePkgs;
    pkgsDir = fixturesRoot + "/pkgs";
    inherit hardening;
  };

  fixtureDevShells = discover.discoverDevShells {
    pkgs = fixturePkgs;
    inherit
      system
      inputs
      hardening
      formalLib
      ;
    devshellsDir = fixturesRoot + "/devshells";
    formalPackages = fixturePackages;
  };

  fixtureChecks = discover.discoverChecks {
    pkgs = fixturePkgs;
    inherit
      system
      self
      inputs
      hardening
      formalLib
      repoRoot
      ;
    checksDir = fixturesRoot + "/checks";
    formalPackages = fixturePackages;
    formalDevShells = fixtureDevShells;
  };

  fixtureTemplates = discover.discoverTemplates (fixturesRoot + "/templates");

  fixtureRestrictedNames = discover.discoverRestrictedNames (fixturesRoot + "/restricted");

  fixtureRestrictedPkgs = import inputs.nixpkgs {
    inherit system;
    overlays = [ fixtureOverlay ];
    config = {
      allowUnfree = false;
      allowUnfreePredicate = pkg: builtins.elem (lib.getName pkg) fixtureRestrictedNames;
    };
  };

  fixtureRestricted = discover.discoverRestricted {
    restrictedPkgs = fixtureRestrictedPkgs;
    inherit
      system
      inputs
      hardening
      formalLib
      ;
    restrictedDir = fixturesRoot + "/restricted";
    formalPackages = fixturePackages;
  };

  assertions = [
    {
      name = "supported-systems-match";
      ok =
        formalLib.supportedSystems == [
          "aarch64-darwin"
          "aarch64-linux"
          "x86_64-linux"
        ];
    }
    {
      name = "self-discovered-flake-structure-check";
      ok =
        builtins.elem "flake-structure" discoveredCheckNames
        && !(lib.hasInfix "flake-structure" flakeNixText);
    }
    {
      name = "elan-github-token-source-none";
      ok =
        hardening.ELAN_GITHUB_TOKEN_SOURCE == "none"
        && hardening.elanEnv.ELAN_GITHUB_TOKEN_SOURCE == "none";
    }
    {
      name = "no-hidden-or-gitkeep-entries-exposed";
      ok =
        hasNoHiddenNames formalPackages
        && hasNoHiddenNames formalDevShells
        && hasNoHiddenNames formalTemplates
        && hasNoHiddenNames formalRestricted
        && lib.all discover.isVisibleName discoveredCheckNames;
    }
    {
      name = "zero-restricted-packages-in-default-outputs";
      ok =
        noRestrictedIn packageNames
        && noRestrictedIn overlayNames
        && lib.all hardening.isFreePackage (builtins.attrValues formalPackages);
    }
    {
      name = "restricted-legacy-namespace-exists";
      ok = builtins.hasAttr "restricted" self.legacyPackages.${system};
    }
    {
      name = "fixture-pkgs-autodiscovery-and-platform-filter";
      ok =
        builtins.attrNames fixturePackages == [
          "hello-dependent"
          "hello-free"
        ]
        && builtins.hasAttr "other-platform" fixturePkgs
        && !(builtins.hasAttr "other-platform" fixturePackages)
        && hasNoHiddenNames fixturePackages;
    }
    {
      name = "fixture-devshells-autodiscovery-and-extension";
      ok =
        builtins.attrNames fixtureDevShells == [
          "sample"
          "sample-ext"
        ]
        && lib.isDerivation fixtureDevShells.sample
        && lib.isDerivation fixtureDevShells.sample-ext;
    }
    {
      name = "fixture-checks-autodiscovery";
      ok =
        builtins.attrNames fixtureChecks == [ "sample-check" ]
        && lib.isDerivation fixtureChecks.sample-check;
    }
    {
      name = "fixture-templates-autodiscovery";
      ok =
        builtins.attrNames fixtureTemplates == [ "sample-tpl" ]
        && fixtureTemplates.sample-tpl.description == "Synthetic template fixture for auto-discovery tests"
        && builtins.pathExists (fixtureTemplates.sample-tpl.path + "/flake.nix");
    }
    {
      name = "fixture-restricted-autodiscovery-and-isolation";
      ok =
        builtins.attrNames fixtureRestricted == [
          "restricted-demo"
          "restricted-demo-shell"
        ]
        && !(hardening.isFreePackage fixtureRestricted.restricted-demo)
        && !(builtins.hasAttr "restricted-demo" fixturePackages)
        && lib.isDerivation fixtureRestricted.restricted-demo-shell;
    }
  ];

  failed = builtins.filter (a: !a.ok) assertions;
in
assert lib.assertMsg (failed == [ ]) (
  "flake-structure check failed assertions: " + lib.concatMapStringsSep ", " (a: a.name) failed
);
pkgs.runCommand "formal-nix-flake-structure-check" { } ''
  mkdir -p "$out"
  cat > "$out/report.txt" <<'EOF'
  system=${system}
  elan_github_token_source=${hardening.ELAN_GITHUB_TOKEN_SOURCE}
  assertions_passed=${toString (builtins.length assertions)}
  unrestricted_packages=${toString (builtins.length packageNames)}
  restricted_entries=${toString (builtins.length restrictedNames)}
  EOF
''
