{ lib }:

let
  readDirSafe = dir: if builtins.pathExists dir then builtins.readDir dir else { };

  isVisibleName = name: !(lib.hasPrefix "." name);

  # Subdirectories `<dir>/<name>` containing `<markerFile>` (ignoring dotfiles).
  discoverSubdirsWithFile =
    markerFile: dir:
    let
      entries = readDirSafe dir;
      isMatch =
        name: entryType:
        isVisibleName name
        && entryType == "directory"
        && builtins.pathExists (dir + "/${name}/${markerFile}");
    in
    builtins.attrNames (lib.filterAttrs isMatch entries);

  # Visible `.nix` regular files `<dir>/<name>.nix` mapped to `{ <name> = <path>; }`.
  discoverNixFiles =
    dir:
    let
      entries = readDirSafe dir;
      isMatch =
        name: entryType: isVisibleName name && entryType == "regular" && lib.hasSuffix ".nix" name;
      matched = lib.filterAttrs isMatch entries;
    in
    lib.mapAttrs' (
      fileName: _: lib.nameValuePair (lib.removeSuffix ".nix" fileName) (dir + "/${fileName}")
    ) matched;

  # Call a Nix file via `lib.callPackageWith` while only injecting keys from
  # `extraArgs` that the target function explicitly requests.
  callFileWithExtra =
    baseScope: extraArgs: filePath:
    let
      raw = import filePath;
    in
    if builtins.isFunction raw then
      let
        acceptedExtra = lib.intersectAttrs (builtins.functionArgs raw) extraArgs;
      in
      lib.callPackageWith (baseScope // acceptedExtra) raw { }
    else
      raw;

  discoverPackageNames = pkgsDir: discoverSubdirsWithFile "default.nix" pkgsDir;

  discoverRestrictedNames =
    restrictedDir:
    let
      pkgNames = discoverSubdirsWithFile "default.nix" restrictedDir;
      shellNames = map (name: "${name}-shell") (discoverSubdirsWithFile "shell.nix" restrictedDir);
    in
    lib.unique (pkgNames ++ shellNames);

  # Compose all unrestricted packages from `pkgs/<name>/default.nix` into an overlay.
  discoverOverlayPackages =
    {
      final,
      prev,
      pkgsDir,
      inputs ? { },
      hardening,
      formalLib ? { },
    }:
    let
      names = discoverPackageNames pkgsDir;
      extraArgs = {
        inherit
          prev
          inputs
          hardening
          formalLib
          ;
      };
    in
    lib.genAttrs names (name: callFileWithExtra final extraArgs (pkgsDir + "/${name}/default.nix"));

  # Extract unrestricted packages for `packages.<system>`, enforcing free licenses
  # and filtering by `meta.platforms` so platform-specific packages never break
  # `nix flake check` on other supported systems.
  discoverPackages =
    {
      pkgs,
      pkgsDir,
      hardening,
    }:
    let
      names = discoverPackageNames pkgsDir;
      resolved = lib.genAttrs names (
        name:
        let
          drv = pkgs.${name};
        in
        assert lib.assertMsg (lib.isDerivation drv)
          "pkgs/${name}/default.nix must evaluate to a derivation";
        assert lib.assertMsg (hardening.isFreePackage drv)
          "pkgs/${name}/default.nix declares non-free license metadata; move it under restricted/ so it stays isolated in legacyPackages.<system>.restricted";
        drv
      );
    in
    lib.filterAttrs (_: drv: lib.meta.availableOn pkgs.stdenv.hostPlatform drv) resolved;

  # Discover `devshells/<name>.nix` with fixed-point `devShells` so shells can
  # compose or extend sibling shells (e.g., `tlaplus-proof` extending `tlaplus`).
  discoverDevShells =
    {
      pkgs,
      devshellsDir,
      system ? pkgs.stdenv.hostPlatform.system,
      inputs ? { },
      hardening,
      formalLib ? { },
      formalPackages ? { },
    }:
    let
      files = discoverNixFiles devshellsDir;
      shells = lib.fix (
        selfShells:
        lib.mapAttrs (
          _: filePath:
          callFileWithExtra pkgs {
            inherit
              pkgs
              system
              inputs
              hardening
              formalLib
              formalPackages
              ;
            devShells = selfShells;
          } filePath
        ) files
      );
    in
    lib.filterAttrs (
      _: drv: !(drv ? meta && drv.meta ? platforms) || lib.meta.availableOn pkgs.stdenv.hostPlatform drv
    ) shells;

  # Discover `checks/<name>.nix` for `checks.<system>`.
  discoverChecks =
    {
      pkgs,
      checksDir,
      system ? pkgs.stdenv.hostPlatform.system,
      self ? null,
      inputs ? { },
      hardening,
      formalLib ? { },
      formalPackages ? { },
      formalDevShells ? { },
      formalTemplates ? { },
      formalRestricted ? { },
      repoRoot ? null,
    }:
    let
      files = discoverNixFiles checksDir;
      checks = lib.mapAttrs (
        _: filePath:
        callFileWithExtra pkgs {
          inherit
            pkgs
            system
            self
            inputs
            hardening
            formalLib
            formalPackages
            formalDevShells
            formalTemplates
            formalRestricted
            repoRoot
            ;
        } filePath
      ) files;
    in
    lib.filterAttrs (
      _: drv: !(drv ? meta && drv.meta ? platforms) || lib.meta.availableOn pkgs.stdenv.hostPlatform drv
    ) checks;

  # Discover `templates/<name>/flake.nix` for `templates.<name>`.
  discoverTemplates =
    templatesDir:
    let
      names = discoverSubdirsWithFile "flake.nix" templatesDir;
    in
    lib.genAttrs names (
      name:
      let
        templatePath = templatesDir + "/${name}";
        flakePath = templatePath + "/flake.nix";
        metaPath = templatePath + "/meta.nix";
        meta = if builtins.pathExists metaPath then import metaPath else { };
        flakeMeta = import flakePath;
        description = meta.description or flakeMeta.description or "Artagon formal-nix template: ${name}";
      in
      meta
      // {
        path = templatePath;
        inherit description;
      }
    );

  # Discover `restricted/<name>/default.nix` (and optional `restricted/<name>/shell.nix`
  # exposed as `<name>-shell`) strictly under `legacyPackages.<system>.restricted`.
  # Does NOT filter by `meta.platforms` so unsupported platforms surface explicit
  # platform-rejection assertions rather than silently disappearing.
  discoverRestricted =
    {
      restrictedPkgs,
      restrictedDir,
      system ? restrictedPkgs.stdenv.hostPlatform.system,
      inputs ? { },
      hardening,
      formalLib ? { },
      formalPackages ? { },
    }:
    let
      pkgDirs = discoverSubdirsWithFile "default.nix" restrictedDir;
      shellDirs = builtins.filter (name: !(builtins.elem "${name}-shell" pkgDirs)) (
        discoverSubdirsWithFile "shell.nix" restrictedDir
      );
      pkgSpecs = lib.genAttrs pkgDirs (name: restrictedDir + "/${name}/default.nix");
      shellSpecs = builtins.listToAttrs (
        map (name: {
          name = "${name}-shell";
          value = restrictedDir + "/${name}/shell.nix";
        }) shellDirs
      );
      allSpecs = pkgSpecs // shellSpecs;
    in
    lib.fix (
      selfRestricted:
      lib.mapAttrs (
        _: filePath:
        callFileWithExtra (restrictedPkgs // selfRestricted) {
          pkgs = restrictedPkgs;
          inherit
            restrictedPkgs
            system
            inputs
            hardening
            formalLib
            formalPackages
            ;
          restricted = selfRestricted;
        } filePath
      ) allSpecs
    );
in
{
  inherit
    callFileWithExtra
    discoverChecks
    discoverDevShells
    discoverNixFiles
    discoverOverlayPackages
    discoverPackageNames
    discoverPackages
    discoverRestricted
    discoverRestrictedNames
    discoverSubdirsWithFile
    discoverTemplates
    isVisibleName
    ;
}
