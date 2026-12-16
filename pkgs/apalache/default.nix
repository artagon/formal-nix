{
  lib,
  stdenv,
  bash,
  coreutils,
  jdk,
  python3,
  fetchurl,
  tlaplus,
  formalLib,
}:

let
  version = "0.63.0";

  expectedSolverLibs =
    {
      aarch64-darwin = {
        z3 = "com/microsoft/z3/osx/aarch64/libz3.dylib";
        cvc5 = "cvc5-libs/osx/aarch_64/libcvc5jni.dylib";
      };
      aarch64-linux = {
        z3 = "com/microsoft/z3/linux/aarch64/libz3.so";
        cvc5 = "cvc5-libs/linux/aarch_64/libcvc5jni.so";
      };
      x86_64-linux = {
        z3 = "com/microsoft/z3/linux/amd64/libz3.so";
        cvc5 = "cvc5-libs/linux/x86_64/libcvc5jni.so";
      };
    }
    .${stdenv.hostPlatform.system}
      or (throw "Unsupported platform for apalache: ${stdenv.hostPlatform.system}");

  linuxLdLibraryPath =
    if stdenv.hostPlatform.isLinux then
      ''export LD_LIBRARY_PATH="${
        lib.makeLibraryPath [ stdenv.cc.cc.lib ]
      }''${LD_LIBRARY_PATH:+:''${LD_LIBRARY_PATH}}"''
    else
      "# macOS resolves bundled solver dylibs without LD_LIBRARY_PATH";
in
stdenv.mkDerivation {
  pname = "apalache";
  inherit version;

  src = fetchurl {
    url = "https://github.com/apalache-mc/apalache/releases/download/v${version}/apalache-${version}.tgz";
    hash = "sha256-p1bpavJJvzPNdilmeklHLLJqyCJ8SFg9oTm0FINNWd8=";
  };

  nativeBuildInputs = [
    jdk
    python3
  ];

  dontConfigure = true;
  dontBuild = true;
  dontStrip = true;

  installPhase = ''
    runHook preInstall

    mkdir -p "$out/bin" "$out/lib" "$out/share/apalache" "$out/share/licenses/apalache"
    install -Dm644 lib/apalache.jar "$out/lib/apalache.jar"
    install -Dm644 LICENSE "$out/share/licenses/apalache/LICENSE"

    # Inject telemetry-patched ExecutionStatisticsCollector bytecode into apalache.jar.
    chmod u+w "$out/lib/apalache.jar"
    "${jdk}/bin/jar" uf "$out/lib/apalache.jar" \
      -C "${tlaplus.patchedEscClasses}" 'util/ExecutionStatisticsCollector.class' \
      -C "${tlaplus.patchedEscClasses}" 'util/ExecutionStatisticsCollector$Selection.class'

    # Inventory bundled native solver libraries and embedded license/notice files,
    # failing closed if the current host target's Z3 or cvc5 library is absent.
    python3 - "$out/lib/apalache.jar" "$out/share/apalache/SOLVER_NOTICES.txt" \
      "${version}" "${expectedSolverLibs.z3}" "${expectedSolverLibs.cvc5}" <<'PY'
    import re
    import sys
    import zipfile
    from pathlib import Path

    jar_path, notices_out, version, expected_z3, expected_cvc5 = sys.argv[1:6]
    with zipfile.ZipFile(jar_path, "r") as zf:
        entries = sorted(zf.namelist())

    z3_libs = [e for e in entries if e.startswith("com/microsoft/z3/") and re.search(r"\.(so|dylib)$", e)]
    cvc5_libs = [e for e in entries if e.startswith("cvc5-libs/") and re.search(r"\.(so|dylib)$", e)]
    notices = [
        e for e in entries
        if re.search(r"(?:LICENSE|NOTICE|License)", e) and not e.endswith(".class")
    ]

    if expected_z3 not in z3_libs:
        raise SystemExit(f"Missing expected bundled Z3 native library: {expected_z3}")
    if expected_cvc5 not in cvc5_libs:
        raise SystemExit(f"Missing expected bundled cvc5 native library: {expected_cvc5}")

    lines = [
        f"Apalache {version} bundled native solver inventory (verified at install time)",
        f"Host expected Z3: {expected_z3}",
        f"Host expected cvc5: {expected_cvc5}",
        "",
        "Bundled Z3 (z3-turnkey 4.14.1, MIT) native libraries:",
        *[f"  {p}" for p in z3_libs],
        "",
        "Bundled cvc5 (1.3.4, BSD-3-Clause) native libraries:",
        *[f"  {p}" for p in cvc5_libs],
        "",
        "Embedded third-party license/notice entries inside lib/apalache.jar:",
        *[f"  {p}" for p in notices],
        "",
    ]
    Path(notices_out).write_text("\n".join(lines), encoding="utf-8")
    PY

    substitute ${./apalache-mc.sh} "$out/bin/apalache-mc" \
      --replace-fail '@bash@' '${bash}' \
      --replace-fail '@coreutils@' '${coreutils}' \
      --replace-fail '@jdk@' '${jdk}' \
      --replace-fail '@linuxLdLibraryPath@' '${linuxLdLibraryPath}' \
      --replace-fail '@out@' "$out"
    chmod 0755 "$out/bin/apalache-mc"

    runHook postInstall
  '';

  passthru = {
    expectedZ3 = expectedSolverLibs.z3;
    expectedCvc5 = expectedSolverLibs.cvc5;
    inherit jdk;
  };

  meta = {
    description = "Symbolic model checker for TLA+ using Z3 and cvc5 SMT solvers (hardened)";
    homepage = "https://apalache-mc.org/";
    license = lib.licenses.asl20;
    mainProgram = "apalache-mc";
    platforms = formalLib.supportedSystems;
  };
}
