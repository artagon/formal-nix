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
}:

let
  lib = pkgs.lib;
  shlibExt = pkgs.stdenv.hostPlatform.extensions.sharedLibrary;

  expectedTemplateSpecs = {
    dafny = {
      defaultShell = "dafny";
      extraShells = {
        full = "dafny-full";
      };
      requiredFiles = [
        "flake.nix"
        "README.md"
        "Counter.dfy"
      ];
    };
    lean-lake = {
      defaultShell = "lean";
      extraShells = {
        hermetic = "lean-hermetic";
      };
      requiredFiles = [
        "flake.nix"
        "README.md"
        "lakefile.toml"
        "lean-toolchain"
        "Spec.lean"
        "Main.lean"
      ];
    };
    tlaplus = {
      defaultShell = "tlaplus";
      extraShells = {
        proof = "tlaplus-proof";
      };
      requiredFiles = [
        "flake.nix"
        "README.md"
        "Counter.tla"
        "Counter.cfg"
        "Counter.qnt"
      ];
    };
    formal-all = {
      defaultShell = "formal";
      extraShells = { };
      requiredFiles = [
        "flake.nix"
        "README.md"
        "Counter.dfy"
        "Counter.tla"
        "Counter.cfg"
        "Spec.lean"
      ];
    };
  };

  expectedTemplateNames = lib.sort (a: b: a < b) (builtins.attrNames expectedTemplateSpecs);

  expectedShellNames = [
    "dafny"
    "dafny-full"
    "default"
    "formal"
    "lean"
    "lean-hermetic"
    "tlaplus"
    "tlaplus-proof"
  ];

  expectedAstGrepConfig = "${formalPackages.formal-ast-grep-config}/share/formal-ast-grep/sgconfig.yml";

  restrictedNames = lib.unique (
    hardening.restrictedPackageNames ++ builtins.attrNames formalRestricted
  );

  # Collect 32-char store hashes of evaluable restricted derivations with string
  # context discarded so this unrestricted check never depends on or realizes
  # any `legacyPackages.<system>.restricted` derivation.
  restrictedStoreHashes = builtins.filter (x: x != null) (
    map (
      name:
      let
        res = builtins.tryEval (builtins.unsafeDiscardStringContext formalRestricted.${name}.outPath);
      in
      if res.success then builtins.substring 11 32 res.value else null
    ) (builtins.attrNames formalRestricted)
  );

  shellDirectInputs =
    shell:
    (shell.nativeBuildInputs or [ ])
    ++ (shell.buildInputs or [ ])
    ++ (shell.propagatedBuildInputs or [ ])
    ++ (shell.propagatedNativeBuildInputs or [ ])
    ++ (shell.depsBuildBuild or [ ])
    ++ (shell.depsHostHost or [ ])
    ++ (shell.depsTargetTarget or [ ]);

  shellInputDrvPaths =
    shell: map (drv: builtins.unsafeDiscardStringContext drv.drvPath) (shellDirectInputs shell);

  shellHasPkg =
    shell: pkg:
    builtins.elem (builtins.unsafeDiscardStringContext pkg.drvPath) (shellInputDrvPaths shell);

  templateEvalOk =
    name: spec:
    let
      tpl = formalTemplates.${name};
      flakePath = tpl.path + "/flake.nix";
      flakeText = builtins.readFile flakePath;
      flakeAttr = import flakePath;
      evaluated = flakeAttr.outputs {
        self = null;
        nixpkgs = inputs.nixpkgs;
        formal-nix = self;
      };
      allSystemsDefaultMatch = lib.all (
        sys: evaluated.devShells.${sys}.default == self.devShells.${sys}.${spec.defaultShell}
      ) formalLib.supportedSystems;
      allSystemsExtrasMatch = lib.all (
        extraName:
        let
          targetShell = spec.extraShells.${extraName};
        in
        lib.all (
          sys: evaluated.devShells.${sys}.${extraName} == self.devShells.${sys}.${targetShell}
        ) formalLib.supportedSystems
      ) (builtins.attrNames spec.extraShells);
    in
    builtins.isString (tpl.description or null)
    && tpl.description != ""
    && builtins.pathExists tpl.path
    && lib.all (f: builtins.pathExists (tpl.path + "/${f}")) spec.requiredFiles
    && lib.hasInfix "github:artagon/formal-nix" flakeText
    && lib.hasInfix "nixpkgs" flakeText
    && builtins.isAttrs flakeAttr
    && builtins.isFunction (flakeAttr.outputs or null)
    && allSystemsDefaultMatch
    && allSystemsExtrasMatch;

  evalAssertions = [
    {
      name = "expected-templates-discovered";
      ok = builtins.attrNames formalTemplates == expectedTemplateNames;
    }
    {
      name = "expected-devshells-discovered";
      ok = builtins.attrNames formalDevShells == expectedShellNames;
    }
    {
      name = "default-shell-aliases-formal";
      ok = formalDevShells.default == formalDevShells.formal;
    }
    {
      name = "no-restricted-shell-names-exposed";
      ok = lib.all (n: !(builtins.elem n restrictedNames)) (builtins.attrNames formalDevShells);
    }
    {
      name = "all-devshells-export-formal-ast-grep-config";
      ok = lib.all (
        name:
        lib.isDerivation formalDevShells.${name}
        && (formalDevShells.${name}.FORMAL_AST_GREP_CONFIG or null) == expectedAstGrepConfig
      ) expectedShellNames;
    }
    {
      name = "dafny-shells-env-and-ast-tooling";
      ok =
        lib.all
          (
            name:
            let
              s = formalDevShells.${name};
            in
            (s.DOTNET_CLI_TELEMETRY_OPTOUT or null) == "1"
            && (s.DOTNET_NOLOGO or null) == "1"
            && shellHasPkg s formalPackages.dafny
            && shellHasPkg s formalPackages.z3_4_16
            && shellHasPkg s formalPackages.tree-sitter-dafny
            && shellHasPkg s formalPackages.formal-ast-grep-config
            && shellHasPkg s pkgs.ast-grep
            && shellHasPkg s pkgs.tree-sitter
          )
          [
            "dafny"
            "dafny-full"
          ];
    }
    {
      name = "lean-shells-dual-lane-and-ast-tooling";
      ok =
        (formalDevShells.lean.ELAN_GITHUB_TOKEN_SOURCE or null) == "none"
        && shellHasPkg formalDevShells.lean pkgs.elan
        && !(shellHasPkg formalDevShells.lean pkgs.leanPackages.lean4)
        && (formalDevShells.lean-hermetic.ELAN_GITHUB_TOKEN_SOURCE or null) == "none"
        && (formalDevShells.lean-hermetic.LAKE_NO_CACHE or null) == "1"
        && (formalDevShells.lean-hermetic.RESERVOIR_API_URL or null) == ""
        && shellHasPkg formalDevShells.lean-hermetic pkgs.leanPackages.lean4
        && !(shellHasPkg formalDevShells.lean-hermetic pkgs.elan)
        &&
          lib.all
            (
              name:
              let
                s = formalDevShells.${name};
              in
              shellHasPkg s formalPackages.lean-lsp-mcp
              && shellHasPkg s formalPackages.lean-probe
              && shellHasPkg s formalPackages.tree-sitter-lean
              && shellHasPkg s formalPackages.formal-ast-grep-config
              && shellHasPkg s pkgs.ast-grep
              && shellHasPkg s pkgs.tree-sitter
            )
            [
              "lean"
              "lean-hermetic"
            ];
    }
    {
      name = "tlaplus-shell-non-proof-tools";
      ok =
        let
          s = formalDevShells.tlaplus;
        in
        (s.TLAPLUS_ENABLE_STATS or null) == "0"
        && lib.all (shellHasPkg s) [
          formalPackages.manyan
          formalPackages.tla-rs
          formalPackages.tlaplus-tlx
          formalPackages.tlauc
          formalPackages.tlaplus
          formalPackages.apalache
          formalPackages.quint
          formalPackages.tree-sitter-tlaplus
          formalPackages.tree-sitter-tlaplus-cfg
          formalPackages.tree-sitter-quint
          formalPackages.formal-ast-grep-config
          pkgs.ast-grep
          pkgs.tree-sitter
        ]
        && !(shellHasPkg s formalPackages.tlaps)
        && !(shellHasPkg s formalPackages.tlapm-mcp);
    }
    {
      name = "tlaplus-proof-shell-extends-tlaplus";
      ok =
        let
          s = formalDevShells.tlaplus-proof;
        in
        (s.TLAPLUS_ENABLE_STATS or null) == "0"
        && lib.all (shellHasPkg s) [
          formalPackages.manyan
          formalPackages.tla-rs
          formalPackages.tlaplus-tlx
          formalPackages.tlauc
          formalPackages.tlaplus
          formalPackages.apalache
          formalPackages.quint
          formalPackages.tlaps
          formalPackages.tlapm-mcp
          formalPackages.tree-sitter-tlaplus
          formalPackages.tree-sitter-tlaplus-cfg
          formalPackages.tree-sitter-quint
          formalPackages.formal-ast-grep-config
          pkgs.ast-grep
          pkgs.tree-sitter
        ];
    }
    {
      name = "formal-shell-unifies-all-unrestricted-packages";
      ok =
        let
          s = formalDevShells.formal;
        in
        (s.DOTNET_CLI_TELEMETRY_OPTOUT or null) == "1"
        && (s.DOTNET_NOLOGO or null) == "1"
        && (s.ELAN_GITHUB_TOKEN_SOURCE or null) == "none"
        && (s.TLAPLUS_ENABLE_STATS or null) == "0"
        && lib.all (shellHasPkg s) (builtins.attrValues formalPackages)
        && shellHasPkg s pkgs.ast-grep
        && shellHasPkg s pkgs.tree-sitter
        && shellHasPkg s pkgs.elan;
    }
  ]
  ++ lib.mapAttrsToList (name: spec: {
    name = "template-${name}-structure-and-cross-system-eval";
    ok = templateEvalOk name spec;
  }) expectedTemplateSpecs;

  failedAssertions = builtins.filter (a: !a.ok) evalAssertions;

  shellClosureRoot =
    name: shell:
    pkgs.writeText "devshell-inputs-${name}.txt" (
      lib.concatStringsSep "\n" (
        (map toString (shellDirectInputs shell))
        ++ lib.optional (shell ? FORMAL_AST_GREP_CONFIG) shell.FORMAL_AST_GREP_CONFIG
      )
    );

  shellClosureGraphs = lib.concatMap (name: [
    "closure-${name}"
    (shellClosureRoot name formalDevShells.${name})
  ]) expectedShellNames;

  restrictedAuditConfigJson = builtins.toJSON {
    shells = expectedShellNames;
    restrictedNames = restrictedNames;
    restrictedStoreHashes = restrictedStoreHashes;
  };
in
assert lib.assertMsg (failedAssertions == [ ]) (
  "templates check failed assertions: " + lib.concatMapStringsSep ", " (a: a.name) failedAssertions
);
pkgs.runCommand "formal-nix-templates-check"
  {
    nativeBuildInputs = [
      pkgs.ast-grep
      pkgs.tree-sitter
      pkgs.jq
      pkgs.nix
      pkgs.python3
      pkgs.leanPackages.lean4
      pkgs.gitMinimal
      formalPackages.formal-ast-grep-config
    ];
    exportReferencesGraph = shellClosureGraphs;
    passAsFile = [ "restrictedAuditConfigJson" ];
    inherit restrictedAuditConfigJson;
  }
  ''
    set -euo pipefail

    work="$(mktemp -d)"
    trap 'rm -rf -- "$work"' EXIT

    # =========================================================================
    # 1. Restricted-closure audit across all 8 non-restricted devShells
    # =========================================================================
    python3 - "$restrictedAuditConfigJsonPath" "$PWD" <<'PY'
    import json
    import re
    import sys
    from pathlib import Path

    cfg = json.loads(Path(sys.argv[1]).read_text(encoding="utf-8"))
    graph_dir = Path(sys.argv[2])

    restricted_names = cfg["restrictedNames"]
    restricted_hashes = set(cfg["restrictedStoreHashes"])
    name_patterns = [
        (rname, re.compile(rf"^/nix/store/[a-z0-9]{{32}}-{re.escape(rname)}(-|$)"))
        for rname in restricted_names
    ]

    total_paths = 0
    for shell_name in cfg["shells"]:
        graph_file = graph_dir / f"closure-{shell_name}"
        lines = graph_file.read_text(encoding="utf-8").splitlines()
        store_paths = sorted({line for line in lines if line.startswith("/nix/store/")})
        assert len(store_paths) > 0, f"empty closure graph for devShells.{shell_name}"
        total_paths += len(store_paths)

        for sp in store_paths:
            store_hash = sp[len("/nix/store/"):len("/nix/store/") + 32]
            if store_hash in restricted_hashes:
                raise SystemExit(
                    f"SECURITY FAILURE: devShells.{shell_name} closure contains restricted store path: {sp}"
                )
            for rname, pat in name_patterns:
                if pat.match(sp):
                    raise SystemExit(
                        f"SECURITY FAILURE: devShells.{shell_name} closure matches restricted name '{rname}': {sp}"
                    )

    print(f"Restricted-closure audit passed: {len(cfg['shells'])} shells, {total_paths} transitive path entries, 0 restricted hits.")
    PY

    # =========================================================================
    # 2. Offline syntax validation of every template flake.nix
    # =========================================================================
    home_nix="$work/home-nix"
    mkdir -p "$home_nix"
    for tpl_flake in \
      "${formalTemplates.dafny.path}/flake.nix" \
      "${formalTemplates.lean-lake.path}/flake.nix" \
      "${formalTemplates.tlaplus.path}/flake.nix" \
      "${formalTemplates.formal-all.path}/flake.nix"
    do
      HOME="$home_nix" XDG_CACHE_HOME="$work/nix-cache" XDG_CONFIG_HOME="$work/nix-config" \
        XDG_DATA_HOME="$work/nix-data" \
        nix-instantiate --store 'dummy://' --parse "$tpl_flake" >/dev/null
    done
    test -z "$(find "$home_nix" -mindepth 1)"

    # =========================================================================
    # 3. Live offline verification of templates/dafny
    # =========================================================================
    home_dafny="$work/home-dafny"
    mkdir -p "$home_dafny" "$work/dafny-state" "$work/dafny-cache" "$work/dafny-tpl"
    cp -r "${formalTemplates.dafny.path}/." "$work/dafny-tpl/"
    chmod -R u+w "$work/dafny-tpl"

    (
      export HOME="$home_dafny"
      export DOTNET_CLI_HOME="$work/dafny-dotnet"
      export XDG_STATE_HOME="$work/dafny-state"
      export XDG_CACHE_HOME="$work/dafny-cache"
      "${formalPackages.dafny}/bin/dafny" verify "$work/dafny-tpl/Counter.dfy"
      dafny_audit="$("${formalPackages.dafny}/bin/dafny" audit "$work/dafny-tpl/Counter.dfy")"
      printf '%s\n' "$dafny_audit"
      printf '%s\n' "$dafny_audit" | grep -Fq "0 findings"
    )

    # =========================================================================
    # 4. Live offline verification of templates/lean-lake
    # =========================================================================
    home_lean="$work/home-lean"
    mkdir -p "$home_lean" "$work/lean-tpl"
    cp -r "${formalTemplates.lean-lake.path}/." "$work/lean-tpl/"
    chmod -R u+w "$work/lean-tpl"

    (
      export HOME="$home_lean"
      export LAKE_NO_CACHE=1
      export RESERVOIR_API_URL=""
      export ELAN_GITHUB_TOKEN_SOURCE="${hardening.ELAN_GITHUB_TOKEN_SOURCE}"
      export LEAN_CC="${pkgs.stdenv.cc}/bin/cc"
      export LEAN_NUM_THREADS="$NIX_BUILD_CORES"
      cd "$work/lean-tpl"
      lake build --no-ansi
      lake env leanchecker --fresh Spec
      exe_out="$(.lake/build/bin/formal_starter)"
      printf '%s\n' "$exe_out" | grep -Fq "counter: 0 -> 1 (limit 3)"
    )

    # =========================================================================
    # 5. Live offline verification of templates/tlaplus
    # =========================================================================
    home_tla="$work/home-tla"
    mkdir -p "$home_tla" "$work/tla-tpl"
    cp -r "${formalTemplates.tlaplus.path}/." "$work/tla-tpl/"
    chmod -R u+w "$work/tla-tpl"

    (
      export HOME="$home_tla"
      export TLAPLUS_ENABLE_STATS=0
      cd "$work/tla-tpl"

      "${formalPackages.manyan}/bin/manyan" -lint Counter.tla
      "${formalPackages.manyan}/bin/manyan" -config Counter.cfg Counter.tla
      "${formalPackages.tlaplus-tlx}/bin/tlx" check Counter.tla -config Counter.cfg
      "${formalPackages.tla-rs}/bin/tla" Counter.tla --validate
      "${formalPackages.tlaplus}/bin/tlasany" Counter.tla

      tlc_out="$("${formalPackages.tlaplus}/bin/tlc" -workers 1 -metadir "$work/tla-meta" \
        -config Counter.cfg Counter.tla)"
      printf '%s\n' "$tlc_out" | grep -Fq "Model checking completed. No error has been found."

      apa_out="$("${formalPackages.apalache}/bin/apalache-mc" check \
        --out-dir="$work/apalache-out" --length=4 --inv=InRange Counter.tla)"
      printf '%s\n' "$apa_out" | grep -Fq "The outcome is: NoError"

      "${formalPackages.quint}/bin/quint" typecheck Counter.qnt
      "${formalPackages.quint}/bin/quint" run --main=Counter --max-samples=10 --max-steps=5 \
        --invariant=inv Counter.qnt
    )
    test ! -e "$home_tla/.tlaplus"

    # =========================================================================
    # 6. Live offline verification of templates/formal-all
    # =========================================================================
    home_all="$work/home-all"
    mkdir -p "$home_all" "$work/all-state" "$work/all-cache" "$work/formal-all-tpl"
    cp -r "${formalTemplates.formal-all.path}/." "$work/formal-all-tpl/"
    chmod -R u+w "$work/formal-all-tpl"

    (
      export HOME="$home_all"
      export DOTNET_CLI_HOME="$work/all-dotnet"
      export XDG_STATE_HOME="$work/all-state"
      export XDG_CACHE_HOME="$work/all-cache"
      export TLAPLUS_ENABLE_STATS=0
      cd "$work/formal-all-tpl"

      "${formalPackages.dafny}/bin/dafny" verify Counter.dfy
      all_dafny_audit="$("${formalPackages.dafny}/bin/dafny" audit Counter.dfy)"
      printf '%s\n' "$all_dafny_audit" | grep -Fq "0 findings"

      "${formalPackages.manyan}/bin/manyan" -config Counter.cfg Counter.tla
      all_tlc_out="$("${formalPackages.tlaplus}/bin/tlc" -workers 1 -metadir "$work/all-tlc-meta" \
        -config Counter.cfg Counter.tla)"
      printf '%s\n' "$all_tlc_out" | grep -Fq "Model checking completed. No error has been found."

      lean Spec.lean
    )
    test ! -e "$home_all/.tlaplus"

    # =========================================================================
    # 7. Tree-sitter parse + ast-grep anti-cheat audit across all 4 templates
    # =========================================================================
    home_ast="$work/home-ast"
    mkdir -p "$home_ast" "$work/rules"

    cat > "$work/rules/anticheat.yml" <<'EOF'
    id: tlaplus-assume
    language: tlaplus
    severity: warning
    message: TLA+ ASSUME statement detected
    rule:
      pattern: ASSUME $_EXPR
    ---
    id: tlaplus-axiom
    language: tlaplus
    severity: warning
    message: TLA+ AXIOM declaration detected
    rule:
      pattern: AXIOM $_NAME == $_EXPR
    ---
    id: cfg-check-deadlock-false
    language: tlapluscfg
    severity: warning
    message: TLC deadlock checking disabled
    rule:
      pattern: CHECK_DEADLOCK FALSE
    ---
    id: lean-sorry
    language: lean
    severity: warning
    message: Lean sorry escape hatch detected
    rule:
      pattern:
        context: "theorem _t : True := by sorry"
        selector: sorry
    ---
    id: lean-axiom
    language: lean
    severity: warning
    message: Lean axiom declaration detected
    rule:
      pattern: "axiom $NAME : $TYPE"
    ---
    id: dafny-verify-false
    language: dafny
    severity: warning
    message: Dafny {:verify false} attribute detected
    rule:
      pattern:
        context: "method {:verify false} _M() {}"
        selector: attribute
    ---
    id: dafny-assume-axiom
    language: dafny
    severity: warning
    message: Dafny assume {:axiom} detected
    rule:
      pattern:
        context: "method _M() { assume {:axiom} $COND; }"
        selector: assume_statement
    ---
    id: dafny-decreases-star
    language: dafny
    severity: warning
    message: Dafny decreases * detected
    rule:
      pattern:
        context: "method _M() decreases * {}"
        selector: decreases_clause
    EOF

    parse_clean() {
      local libpath="$1"
      local lang="$2"
      local file="$3"
      local tree
      tree="$(HOME="$home_ast" tree-sitter parse --lib-path "$libpath" --lang-name "$lang" "$file")"
      if printf '%s\n' "$tree" | grep -Eq '\((ERROR|MISSING)'; then
        echo "Unexpected ERROR/MISSING in tree-sitter parse of $file ($lang):" >&2
        printf '%s\n' "$tree" >&2
        exit 1
      fi
    }

    parse_clean "${formalPackages.tree-sitter-dafny}/lib/libtree-sitter-dafny${shlibExt}" "dafny" "${formalTemplates.dafny.path}/Counter.dfy"
    parse_clean "${formalPackages.tree-sitter-lean}/lib/libtree-sitter-lean${shlibExt}" "lean" "${formalTemplates.lean-lake.path}/Spec.lean"
    parse_clean "${formalPackages.tree-sitter-lean}/lib/libtree-sitter-lean${shlibExt}" "lean" "${formalTemplates.lean-lake.path}/Main.lean"
    parse_clean "${formalPackages.tree-sitter-tlaplus}/lib/libtree-sitter-tlaplus${shlibExt}" "tlaplus" "${formalTemplates.tlaplus.path}/Counter.tla"
    parse_clean "${formalPackages.tree-sitter-tlaplus-cfg}/lib/libtree-sitter-tlaplus-cfg${shlibExt}" "tlaplus_cfg" "${formalTemplates.tlaplus.path}/Counter.cfg"
    parse_clean "${formalPackages.tree-sitter-quint}/lib/libtree-sitter-quint${shlibExt}" "quint" "${formalTemplates.tlaplus.path}/Counter.qnt"
    parse_clean "${formalPackages.tree-sitter-dafny}/lib/libtree-sitter-dafny${shlibExt}" "dafny" "${formalTemplates.formal-all.path}/Counter.dfy"
    parse_clean "${formalPackages.tree-sitter-tlaplus}/lib/libtree-sitter-tlaplus${shlibExt}" "tlaplus" "${formalTemplates.formal-all.path}/Counter.tla"
    parse_clean "${formalPackages.tree-sitter-tlaplus-cfg}/lib/libtree-sitter-tlaplus-cfg${shlibExt}" "tlaplus_cfg" "${formalTemplates.formal-all.path}/Counter.cfg"
    parse_clean "${formalPackages.tree-sitter-lean}/lib/libtree-sitter-lean${shlibExt}" "lean" "${formalTemplates.formal-all.path}/Spec.lean"

    sgconfig="$(formal-ast-grep-config)"
    test "$sgconfig" = "${expectedAstGrepConfig}"

    HOME="$home_ast" ast-grep scan \
      --config "$sgconfig" \
      --custom-languages allow \
      --rule "$work/rules/anticheat.yml" \
      --json=compact \
      "${formalTemplates.dafny.path}" \
      "${formalTemplates.lean-lake.path}" \
      "${formalTemplates.tlaplus.path}" \
      "${formalTemplates.formal-all.path}" \
      > "$work/anticheat-matches.json"

    jq -e 'length == 0' "$work/anticheat-matches.json" >/dev/null
    test -z "$(find "$home_ast" -mindepth 1)"

    mkdir -p "$out"
    cat > "$out/report.txt" <<EOF
    system=${system}
    templates_verified=${toString (builtins.length expectedTemplateNames)}
    devshells_audited=${toString (builtins.length expectedShellNames)}
    restricted_hits=0
    anticheat_matches=0
    status=passed
    EOF
  ''
