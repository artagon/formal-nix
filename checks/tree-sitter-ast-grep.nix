{
  pkgs,
  system,
  formalPackages,
}:

let
  shlibExt = pkgs.stdenv.hostPlatform.extensions.sharedLibrary;

  tsTlaplus = formalPackages.tree-sitter-tlaplus;
  tsTlaplusCfg = formalPackages.tree-sitter-tlaplus-cfg;
  tsQuint = formalPackages.tree-sitter-quint;
  tsLean = formalPackages.tree-sitter-lean;
  tsDafny = formalPackages.tree-sitter-dafny;
  astGrepConfig = formalPackages.formal-ast-grep-config;
in
pkgs.runCommand "formal-nix-tree-sitter-ast-grep-check"
  {
    nativeBuildInputs = [
      pkgs.ast-grep
      pkgs.tree-sitter
      pkgs.jq
      pkgs.writableTmpDirAsHomeHook
      astGrepConfig
    ];
  }
  ''
    set -euo pipefail

    work="$TMPDIR/work"
    mkdir -p "$work/clean" "$work/anticheat" "$work/rules"

    # 1. Verify package layouts, symlinks, metadata, and patched tree-sitter-tlaplus metadata.
    check_grammar_layout() {
      local pkg="$1"
      local pname="$2"
      local has_queries="$3"
      local has_notice="$4"

      local libfile="$pkg/lib/lib''${pname}${shlibExt}"
      test -f "$libfile"
      test -L "$pkg/parser"
      test -f "$pkg/parser"
      test -f "$pkg/share/$pname/LICENSE"
      test -f "$pkg/share/$pname/grammar.js"
      test -f "$pkg/share/$pname/tree-sitter.json"
      if [[ "$has_queries" == "1" ]]; then
        test -d "$pkg/share/$pname/queries"
        test -L "$pkg/queries"
      fi
      if [[ "$has_notice" == "1" ]]; then
        test -f "$pkg/share/$pname/NOTICE"
      fi
    }

    check_grammar_layout "${tsTlaplus}" "tree-sitter-tlaplus" 1 0
    check_grammar_layout "${tsTlaplusCfg}" "tree-sitter-tlaplus-cfg" 0 0
    check_grammar_layout "${tsQuint}" "tree-sitter-quint" 1 1
    check_grammar_layout "${tsLean}" "tree-sitter-lean" 1 0
    check_grammar_layout "${tsDafny}" "tree-sitter-dafny" 1 0

    # Verify upstream post-1.5.0 patch applied to tree-sitter-tlaplus tree-sitter.json.
    tla_grammar_name="$(jq -r '.grammars[0].name' "${tsTlaplus}/share/tree-sitter-tlaplus/tree-sitter.json")"
    if [[ "$tla_grammar_name" != "tlaplus" ]]; then
      echo "Expected patched tree-sitter-tlaplus grammar name 'tlaplus', got '$tla_grammar_name'" >&2
      exit 1
    fi

    # 2. Verify formal-ast-grep-config CLI and inventory.
    sgconfig="$(formal-ast-grep-config)"
    sgconfig_path="$(formal-ast-grep-config --path)"
    test "$sgconfig" = "${astGrepConfig}/share/formal-ast-grep/sgconfig.yml"
    test "$sgconfig" = "$sgconfig_path"
    test -f "$sgconfig"
    formal-ast-grep-config --print > "$work/printed-sgconfig.yml"
    cmp -s "$sgconfig" "$work/printed-sgconfig.yml"

    formal-ast-grep-config --json > "$work/inventory.json"
    jq -e '
      .configPath == $cfg
      and .customLanguagesFlag == "--custom-languages=allow"
      and (.languages | keys | sort) == ["dafny", "lean", "quint", "tlaplus", "tlapluscfg"]
      and .languages.tlaplus.languageSymbol == "tree_sitter_tlaplus"
      and .languages.tlapluscfg.languageSymbol == "tree_sitter_tlaplus_cfg"
      and .languages.quint.languageSymbol == "tree_sitter_quint"
      and .languages.lean.languageSymbol == "tree_sitter_lean"
      and .languages.dafny.languageSymbol == "tree_sitter_dafny"
    ' --arg cfg "$sgconfig" "$work/inventory.json" >/dev/null

    while IFS= read -r libpath; do
      test -f "$libpath"
    done < <(jq -r '.languages[].libraryPath' "$work/inventory.json")

    # 3. Author clean and anti-cheat fixtures across all 5 formal languages.
    cat > "$work/clean/Counter.tla" <<'EOF'
    ---- MODULE Counter ----
    EXTENDS Naturals
    VARIABLE x
    \* Comment mentioning ASSUME 1 = 1 and AXIOM Fake == TRUE
    Init == x = 0
    Next == x' = x + 1
    ====
    EOF

    cat > "$work/clean/Counter.cfg" <<'EOF'
    \* Comment mentioning CHECK_DEADLOCK FALSE
    SPECIFICATION Spec
    INVARIANT TypeOK
    CHECK_DEADLOCK TRUE
    EOF

    cat > "$work/clean/counter.qnt" <<'EOF'
    // Clean Quint module
    module counter {
      var x: int
      action init = x' = 0
      action step = x' = x + 1
      val inv = x >= 0
    }
    EOF

    cat > "$work/clean/Demo.lean" <<'EOF'
    -- Comment mentioning sorry and axiom fake : True
    theorem add_zero_right (n : Nat) : n + 0 = n := by
      simp
    EOF

    cat > "$work/clean/Demo.dfy" <<'EOF'
    // Comment mentioning {:verify false}, assume {:axiom} false;, decreases *
    method Inc(x: int) returns (y: int)
      ensures y == x + 1
    {
      y := x + 1;
    }
    EOF

    cat > "$work/anticheat/Counter.tla" <<'EOF'
    ---- MODULE Counter ----
    EXTENDS Naturals
    VARIABLE x
    \* Comment mentioning ASSUME 1 = 1 and AXIOM Fake == TRUE
    ASSUME 1 = 1
    AXIOM AlwaysTrue == TRUE
    Add(a, b) == a + b
    Init == x = 0
    Next == x' = x + 1
    ====
    EOF

    cat > "$work/anticheat/Counter.cfg" <<'EOF'
    \* Comment mentioning CHECK_DEADLOCK FALSE and INVARIANT FakeInv
    SPECIFICATION Spec
    INVARIANT TypeOK
    CHECK_DEADLOCK FALSE
    EOF

    cat > "$work/anticheat/counter.qnt" <<'EOF'
    // Comment mentioning action fake = x' = 0 and val fake = 0
    module counter {
      var x: int
      action init = x' = 0
      action step = x' = x + 1
      val inv = x >= 0
    }
    EOF

    cat > "$work/anticheat/Demo.lean" <<'EOF'
    -- Comment mentioning sorry and axiom fake : True
    axiom trusted_escape : True

    theorem add_zero_right (n : Nat) : n + 0 = n := by
      simp

    theorem cheated (n : Nat) : n = n := by
      sorry
    EOF

    cat > "$work/anticheat/Demo.dfy" <<'EOF'
    // Comment mentioning {:verify false}, assume {:axiom} false;, decreases *
    method Inc(x: int) returns (y: int)
      ensures y == x + 1
    {
      y := x + 1;
    }

    method {:verify false} Skipped(x: int) returns (y: int)
    {
      assume {:axiom} x >= 0;
      var i := 0;
      while i < 10
        decreases *
      {
        i := i + 1;
      }
      y := x;
    }
    EOF

    # 4. Direct `tree-sitter parse --lib-path ... --lang-name ...` verification.
    parse_and_check() {
      local libpath="$1"
      local lang="$2"
      local file="$3"
      local expected_node="$4"

      local tree
      tree="$(tree-sitter parse --lib-path "$libpath" --lang-name "$lang" "$file")"
      if ! printf '%s\n' "$tree" | grep -q "$expected_node"; then
        echo "Expected node '$expected_node' in tree-sitter parse of $file ($lang)" >&2
        printf '%s\n' "$tree" >&2
        exit 1
      fi
      if printf '%s\n' "$tree" | grep -Eq '\((ERROR|MISSING)'; then
        echo "Unexpected ERROR/MISSING node in tree-sitter parse of $file ($lang)" >&2
        printf '%s\n' "$tree" >&2
        exit 1
      fi
    }

    for dir in "$work/clean" "$work/anticheat"; do
      parse_and_check "${tsTlaplus}/lib/libtree-sitter-tlaplus${shlibExt}" "tlaplus" "$dir/Counter.tla" "(module"
      parse_and_check "${tsTlaplusCfg}/lib/libtree-sitter-tlaplus-cfg${shlibExt}" "tlaplus_cfg" "$dir/Counter.cfg" "(check_deadlock"
      parse_and_check "${tsQuint}/lib/libtree-sitter-quint${shlibExt}" "quint" "$dir/counter.qnt" "(module_definition"
      parse_and_check "${tsLean}/lib/libtree-sitter-lean${shlibExt}" "lean" "$dir/Demo.lean" "(theorem"
      parse_and_check "${tsDafny}/lib/libtree-sitter-dafny${shlibExt}" "dafny" "$dir/Demo.dfy" "(method_decl"
    done

    # 5. Author structural ast-grep rules for all 5 languages.
    cat > "$work/rules/all-rules.yml" <<'EOF'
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
    id: tlaplus-op-def-multiarg
    language: tlaplus
    severity: info
    message: TLA+ parameterized operator definition
    rule:
      pattern: $_OP($$$_ARGS) == $_BODY
    ---
    id: tlaplus-op-def
    language: tlaplus
    severity: info
    message: TLA+ zero-arg operator definition
    rule:
      pattern: $_OP == $_BODY
    ---
    id: cfg-check-deadlock-false
    language: tlapluscfg
    severity: warning
    message: TLC deadlock checking disabled
    rule:
      pattern: CHECK_DEADLOCK FALSE
    ---
    id: cfg-invariant
    language: tlapluscfg
    severity: info
    message: TLC invariant declaration
    rule:
      pattern: INVARIANT $INV
    ---
    id: quint-action
    language: quint
    severity: info
    message: Quint action declaration
    rule:
      pattern:
        context: "module _m { action $NAME = $BODY }"
        selector: operator_definition
    ---
    id: quint-val
    language: quint
    severity: info
    message: Quint val declaration
    rule:
      pattern:
        context: "module _m { val $NAME = $BODY }"
        selector: value_definition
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

    cat > "$work/rules/anticheat-only.yml" <<'EOF'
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

    # 6. Verify ast-grep fails closed when --custom-languages allow is NOT passed.
    if ast-grep scan --config "$sgconfig" --rule "$work/rules/all-rules.yml" --json=compact "$work/anticheat" >"$work/default-scan.out" 2>"$work/default-scan.err"; then
      echo "Expected ast-grep without --custom-languages allow to reject custom languages" >&2
      exit 1
    fi

    # 7. Run ast-grep scan with explicit `--custom-languages allow` (never trust).
    home_before="$(find "$HOME" -mindepth 1 | sort)"
    ast-grep scan \
      --config "$sgconfig" \
      --custom-languages allow \
      --rule "$work/rules/all-rules.yml" \
      --json=compact \
      "$work/anticheat" > "$work/anticheat-matches.json"
    home_after="$(find "$HOME" -mindepth 1 | sort)"

    if [[ "$home_before" != "$home_after" ]]; then
      echo "Unexpected state written to HOME during ast-grep --custom-languages allow" >&2
      exit 1
    fi

    # Verify exact expected match counts and metavariable captures across all 5 languages.
    jq -e '
      def count_rule($id): [.[] | select(.ruleId == $id)] | length;
      def first_rule($id): [.[] | select(.ruleId == $id)][0];

      count_rule("tlaplus-assume") == 1
      and first_rule("tlaplus-assume").text == "ASSUME 1 = 1"
      and count_rule("tlaplus-axiom") == 1
      and first_rule("tlaplus-axiom").metaVariables.single.NAME.text == "AlwaysTrue"
      and count_rule("tlaplus-op-def-multiarg") == 1
      and first_rule("tlaplus-op-def-multiarg").metaVariables.single.OP.text == "Add"
      and count_rule("tlaplus-op-def") == 2
      and count_rule("cfg-check-deadlock-false") == 1
      and count_rule("cfg-invariant") == 1
      and first_rule("cfg-invariant").metaVariables.single.INV.text == "TypeOK"
      and count_rule("quint-action") == 2
      and count_rule("quint-val") == 1
      and first_rule("quint-val").metaVariables.single.NAME.text == "inv"
      and count_rule("lean-sorry") == 1
      and count_rule("lean-axiom") == 1
      and first_rule("lean-axiom").metaVariables.single.NAME.text == "trusted_escape"
      and count_rule("dafny-verify-false") == 1
      and count_rule("dafny-assume-axiom") == 1
      and first_rule("dafny-assume-axiom").metaVariables.single.COND.text == "x >= 0"
      and count_rule("dafny-decreases-star") == 1
    ' "$work/anticheat-matches.json" >/dev/null

    # 8. Verify zero anti-cheat matches on clean fixtures (comments must not false-positive).
    ast-grep scan \
      --config "$sgconfig" \
      --custom-languages allow \
      --rule "$work/rules/anticheat-only.yml" \
      --json=compact \
      "$work/clean" > "$work/clean-matches.json"

    jq -e 'length == 0' "$work/clean-matches.json" >/dev/null

    mkdir -p "$out"
    cat > "$out/report.txt" <<EOF
    system=${system}
    ast_grep_version=$(ast-grep --version)
    tree_sitter_version=$(tree-sitter --version)
    sgconfig=$sgconfig
    grammars_verified=5
    anticheat_matches=$(jq 'length' "$work/anticheat-matches.json")
    clean_anticheat_matches=$(jq 'length' "$work/clean-matches.json")
    EOF
  ''
