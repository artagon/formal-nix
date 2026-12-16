{
  pkgs,
  hardening,
  formalDevShells,
}:

let
  lib = pkgs.lib;
  leanShell = formalDevShells.lean;
  leanHermeticShell = formalDevShells.lean-hermetic;

  # Real offline Lean library dependency built via nixpkgs buildLakePackage.
  demoDepSrc = pkgs.runCommand "formal-nix-lean-demo-dep-src" { } ''
    mkdir -p "$out/DemoDep"
    cat > "$out/lakefile.toml" <<'EOF'
    name = "DemoDep"
    version = "0.1.0"
    defaultTargets = ["DemoDep"]

    [[lean_lib]]
    name = "DemoDep"
    EOF
    cat > "$out/DemoDep.lean" <<'EOF'
    import DemoDep.Basic
    EOF
    cat > "$out/DemoDep/Basic.lean" <<'EOF'
    namespace DemoDep

    def answer : Nat := 42

    theorem answer_eq : answer = 42 := rfl

    end DemoDep
    EOF
  '';

  demoDep = pkgs.leanPackages.buildLakePackage {
    pname = "DemoDep";
    version = "0.1.0";
    src = demoDepSrc;
    leanPackageName = "DemoDep";
  };
in
assert lib.assertMsg (
  (leanShell.ELAN_GITHUB_TOKEN_SOURCE or null) == "none"
) "devShells.lean must set ELAN_GITHUB_TOKEN_SOURCE=none";
assert lib.assertMsg (
  (leanHermeticShell.ELAN_GITHUB_TOKEN_SOURCE or null) == "none"
) "devShells.lean-hermetic must set ELAN_GITHUB_TOKEN_SOURCE=none";
pkgs.runCommand "formal-nix-lean-check"
  {
    nativeBuildInputs = [
      pkgs.leanPackages.lean4
      pkgs.gitMinimal
      pkgs.jq
      pkgs.writableTmpDirAsHomeHook
    ];
  }
  ''
    set -euo pipefail

    export LAKE_NO_CACHE=1
    export RESERVOIR_API_URL=""
    export ELAN_GITHUB_TOKEN_SOURCE="${hardening.ELAN_GITHUB_TOKEN_SOURCE}"
    export LEAN_CC="${pkgs.stdenv.cc}/bin/cc"
    export LEAN_NUM_THREADS="$NIX_BUILD_CORES"

    if [[ "${leanShell.ELAN_GITHUB_TOKEN_SOURCE}" != "none" ]]; then
      echo "Expected devShells.lean ELAN_GITHUB_TOKEN_SOURCE=none" >&2
      exit 1
    fi

    # Build a downstream Lake project against a writable scratch copy of the
    # read-only /nix/store dependency (defending against nixpkgs#550523).
    work="$TMPDIR/demo-app"
    mkdir -p "$work/DemoApp" "$work/.lake/packages"

    cp -r "${demoDep}" "$work/.lake/packages/DemoDep"
    chmod -R u+w "$work/.lake/packages/DemoDep"

    cat > "$work/lakefile.toml" <<'EOF'
    name = "DemoApp"
    version = "0.1.0"
    defaultTargets = ["DemoApp"]

    [[require]]
    name = "DemoDep"
    path = ".lake/packages/DemoDep"

    [[lean_lib]]
    name = "DemoApp"
    EOF

    cat > "$work/DemoApp.lean" <<'EOF'
    import DemoDep

    namespace DemoApp

    theorem double_answer : DemoDep.answer + DemoDep.answer = 84 := by
      rw [DemoDep.answer_eq]

    end DemoApp
    EOF

    (
      cd "$work"
      lake build --no-ansi
      lake env leanchecker --fresh DemoDep
      lake env leanchecker --fresh DemoApp
    )

    mkdir -p "$out"
    cat > "$out/report.txt" <<'EOF'
    elan_github_token_source=none
    lean4_version=${pkgs.leanPackages.lean4.version}
    demo_dep=${demoDep}
    leanchecker_fresh=passed
    EOF
  ''
