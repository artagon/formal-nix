{
  lib,
  stdenv,
  system,
  fetchFromGitHub,
  leanPackages,
  rustc,
  cargo,
  gitMinimal,
  jq,
  writableTmpDirAsHomeHook,
  hardening,
}:

assert lib.assertMsg (system == "x86_64-linux")
  "restricted.proofcert is supported only on x86_64-linux (CompCert 3.17 Csem / x86_64 ABI; current system: ${system})";

stdenv.mkDerivation (finalAttrs: {
  pname = "proofcert";
  version = "0-unstable-2026-12-15";

  src = fetchFromGitHub {
    owner = "facebookresearch";
    repo = "proofcert";
    rev = "f1eefd7661ea377a7e7467a07a749886bf274939";
    hash = "sha256-LDxb/wCpqv1o2c+uDIstZEyUoMflM5L0NXeVUgwu8vE=";
  };

  nativeBuildInputs = [
    leanPackages.lean4
    rustc
    cargo
    gitMinimal
    jq
    writableTmpDirAsHomeHook
  ];

  configurePhase = ''
    runHook preConfigure
    export LAKE_NO_CACHE=1
    export RESERVOIR_API_URL=""
    export LEAN_CC="${stdenv.cc}/bin/cc"
    export LEAN_NUM_THREADS="$NIX_BUILD_CORES"
    runHook postConfigure
  '';

  buildPhase = ''
    runHook preBuild

    # csyntax2sexp-rs has zero external crate dependencies; build offline.
    (
      cd compcert-port/tools/csyntax2sexp-rs
      cargo build --release --offline --frozen
    )

    # Build the Lean 4 CompCert port and SafeCompCert verifier (Lean core only).
    (
      cd verifier
      lake build --no-ansi
    )

    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall

    mkdir -p "$out/bin" "$out/share/proofcert" "$out/share/licenses/proofcert"

    install -Dm755 \
      compcert-port/tools/csyntax2sexp-rs/target/release/csyntax2sexp-rs \
      "$out/bin/csyntax2sexp-rs"

    cp -r compcert-port verifier tools "$out/share/proofcert/"
    rm -rf "$out/share/proofcert/compcert-port/tools/csyntax2sexp-rs/target"

    install -Dm644 LICENSE "$out/share/licenses/proofcert/LICENSE"
    install -Dm644 NOTICE "$out/share/licenses/proofcert/NOTICE"
    install -Dm644 MANIFEST.tsv "$out/share/licenses/proofcert/MANIFEST.tsv"
    install -Dm644 THIRD_PARTY "$out/share/licenses/proofcert/THIRD_PARTY"
    install -Dm644 compcert-port/COPYING.LGPL-2.1 "$out/share/licenses/proofcert/COPYING.LGPL-2.1"
    install -Dm644 compcert-port/NOTICE "$out/share/licenses/proofcert/compcert-port-NOTICE"

    runHook postInstall
  '';

  meta = {
    description = "Lean 4 CompCert 3.17 Csem verifier and SafeCompCert WP calculus (x86_64-linux only; restricted non-ML-training rider)";
    homepage = "https://github.com/facebookresearch/proofcert";
    license = hardening.restrictedLicenses.apache20NoMl;
    mainProgram = "csyntax2sexp-rs";
    platforms = [ "x86_64-linux" ];
  };
})
