{
  lib,
  stdenv,
  bash,
  coreutils,
  ps,
  jdk,
  gmp,
  zlib,
  autoPatchelfHook,
  fetchurl,
  tlaplus,
  formalLib,
}:

let
  version = "1.6.0-pre.20261216";
  runtimePath = lib.makeBinPath [
    bash
    coreutils
    ps
  ];

  sources = {
    aarch64-darwin = fetchurl {
      url = "https://github.com/artagon/homebrew-formal/releases/download/mirror-tlapm-2026.12.16/tlapm-1.6.0-pre-arm64-darwin.tar.gz";
      hash = "sha256-IUjAki6Lpu6Nj0O7OmYH9jXFNq/k5jNqK7M2l4dP7po=";
    };
    aarch64-linux = fetchurl {
      url = "https://github.com/artagon/homebrew-formal/releases/download/mirror-tlapm-2026.12.16/tlapm-1.6.0-pre-aarch64-linux-gnu.tar.gz";
      hash = "sha256-sZEBN9eKFUjgKEGkrXbiRKoJAazrnTySdMuFF/IzSgg=";
    };
    x86_64-linux = fetchurl {
      url = "https://github.com/artagon/homebrew-formal/releases/download/mirror-tlapm-2026.12.16/tlapm-1.6.0-pre-x86_64-linux-gnu.tar.gz";
      hash = "sha256-pIBdMM/ui9MjDxp2v88kWCM9rbKBe/Kgr6DOmTOI1OE=";
    };
  };
in
stdenv.mkDerivation {
  pname = "tlaps";
  inherit version;

  src =
    sources.${stdenv.hostPlatform.system}
      or (throw "Unsupported platform for tlaps: ${stdenv.hostPlatform.system}");

  nativeBuildInputs = [
    jdk
  ]
  ++ lib.optionals stdenv.hostPlatform.isLinux [
    autoPatchelfHook
  ];

  buildInputs = lib.optionals stdenv.hostPlatform.isLinux [
    stdenv.cc.cc.lib
    gmp
    zlib
  ];

  dontConfigure = true;
  dontBuild = true;
  # Preserve OCaml bytecode / Poly/ML runtime sections intact.
  dontStrip = true;

  installPhase = ''
    runHook preInstall

    mkdir -p "$out/bin" "$out/libexec/tlaps" "$out/share/tlaps" "$out/share/licenses/tlaps"
    cp -r bin lib doc "$out/libexec/tlaps/"

    install -Dm644 "$out/libexec/tlaps/doc/tlapm/LICENSE" "$out/share/licenses/tlaps/LICENSE"

    # Patch bundled SANY tla2tools.jar ExecutionStatisticsCollector bytecode so
    # --parser SANY cannot trigger upstream DNS/HTTPS telemetry by default.
    sany_jar="$out/libexec/tlaps/lib/tlapm/backends/bin/tla2tools.jar"
    chmod u+w "$sany_jar"
    "${jdk}/bin/jar" uf "$sany_jar" \
      -C "${tlaplus.patchedEscClasses}" 'util/ExecutionStatisticsCollector.class' \
      -C "${tlaplus.patchedEscClasses}" 'util/ExecutionStatisticsCollector$Selection.class'

    cat > "$out/share/tlaps/LICENSES_SUMMARY.txt" <<EOF
    TLAPS ${version} mirrored from upstream snapshot mirror-tlapm-2026.12.16
    Primary license: BSD-2-Clause ($out/share/licenses/tlaps/LICENSE)
    Bundled backends (all preserved under $out/libexec/tlaps/lib/tlapm/backends):
      - Isabelle2025 / Pure / TLA+ heaps (BSD-3-Clause)
      - Poly/ML runtime (LGPL-2.1-or-later with linking exception)
      - Z3 SMT solver (MIT)
      - Zenon automated theorem prover (BSD-3-Clause)
      - LS4 / ptl_to_trp temporal prover (BSD-3-Clause / GPL-compatible)
      - tla2tools.jar SANY parser (MIT, patched ExecutionStatisticsCollector)
    EOF

    substitute ${./tlapm.sh} "$out/bin/tlapm" \
      --replace-fail '@bash@' '${bash}' \
      --replace-fail '@jdk@' '${jdk}' \
      --replace-fail '@runtimePath@' '${runtimePath}' \
      --replace-fail '@out@' "$out"
    chmod 0755 "$out/bin/tlapm"

    for tool in tlapm_lsp translate; do
      cat > "$out/bin/$tool" <<EOF
    #!${bash}/bin/bash
    set -euo pipefail
    export JAVA_HOME="\''${JAVA_HOME:-${jdk}}"
    export PATH="\''${JAVA_HOME}/bin:${runtimePath}\''${PATH:+:\''${PATH}}"
    exec "$out/libexec/tlaps/bin/$tool" \''${@+"\$@"}
    EOF
      chmod 0755 "$out/bin/$tool"
    done

    runHook postInstall
  '';

  passthru = {
    inherit jdk;
  };

  meta = {
    description = "TLA+ Proof System (tlapm, tlapm_lsp, translate) with bundled backends and hardened SANY wrapper";
    homepage = "https://proofs.tlapl.us/";
    license = with lib.licenses; [
      bsd2
      mit
      bsd3
      lgpl21Plus
    ];
    mainProgram = "tlapm";
    platforms = formalLib.supportedSystems;
  };
}
