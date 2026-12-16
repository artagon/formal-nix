{
  lib,
  stdenv,
  bash,
  ant,
  jdk,
  fetchurl,
  hardening,
  formalLib,
}:

let
  version = "2026.12.16.022133";
  shortRev = "7c00e6c4f31e";
  communityModulesVersion = "202612160103";

  telemetryPatch = ./tlaplus-disable-telemetry.patch;
  expectedTelemetryPatchSha256 = "d8f613bf8eee8efde022f3f48ba6bd1996212d568c6b072705bf0435bb8e45ba";

  src = fetchurl {
    url = "https://github.com/tlaplus/tlaplus/archive/refs/tags/${version}.tar.gz";
    hash = "sha256-iv/hQKK1p4xxlBVKb0JmCSWzIHlFn+1Zg9rsoioYXvQ=";
  };

  communityModulesJar = fetchurl {
    url = "https://github.com/tlaplus/CommunityModules/releases/download/${communityModulesVersion}/CommunityModules-deps.jar";
    hash = "sha256-YNAQ8RonEc2YSNUq3XzuBJPiNea2fwCweMWUYmz0jrg=";
  };

  # Standalone --release 11 compilation of the telemetry-patched
  # ExecutionStatisticsCollector classes for reuse in Apalache and TLAPS.
  patchedEscClasses = stdenv.mkDerivation {
    pname = "tlaplus-patched-esc-classes";
    inherit version src;

    patches = [ telemetryPatch ];

    nativeBuildInputs = [ jdk ];

    dontConfigure = true;

    buildPhase = ''
      runHook preBuild
      mkdir -p classes
      "${jdk}/bin/javac" --release 11 -d classes \
        tlatools/org.lamport.tlatools/src/util/ExecutionStatisticsCollector.java
      runHook postBuild
    '';

    installPhase = ''
      runHook preInstall
      mkdir -p "$out/util"
      cp classes/util/ExecutionStatisticsCollector.class "$out/util/"
      cp 'classes/util/ExecutionStatisticsCollector$Selection.class' "$out/util/"
      runHook postInstall
    '';
  };

  wrappers = {
    tlc = "tlc2.TLC";
    tlasany = "tla2sany.SANY";
    pcal = "pcal.trans";
    tlatex = "tla2tex.TLA";
    tlarepl = "tlc2.REPL";
    tlafmt-java = "formatter.Main";
  };

  wrapperInstallScript = lib.concatStringsSep "\n" (
    lib.mapAttrsToList (cmd: mainClass: ''
      cat > "$out/bin/${cmd}" <<'EOF'
      #!${bash}/bin/bash
      set -euo pipefail
      export JAVA_HOME="''${JAVA_HOME:-${jdk}}"
      cp="${placeholder "out"}/share/tlaplus/tla2tools.jar:${placeholder "out"}/share/tlaplus/CommunityModules-deps.jar"
      if [[ -n "''${TLA_LIBRARY:-}" ]]
      then
        cp="''${TLA_LIBRARY}:''${cp}"
      fi
      jvm_props=()
      if [[ -n "''${HOME:-}" ]]
      then
        jvm_props+=("-Duser.home=''${HOME}")
      fi
      if [[ -n "''${TMPDIR:-}" ]]
      then
        jvm_props+=("-Djava.io.tmpdir=''${TMPDIR}")
      fi
      exec "''${JAVA_HOME}/bin/java" ''${jvm_props[@]+"''${jvm_props[@]}"} -cp "''${cp}" ${mainClass} ''${@+"$@"}
      EOF
      chmod 0755 "$out/bin/${cmd}"
    '') wrappers
  );
in
assert lib.assertMsg (
  builtins.hashFile "sha256" telemetryPatch == expectedTelemetryPatchSha256
) "pkgs/tlaplus/tlaplus-disable-telemetry.patch SHA-256 mismatch";
assert lib.assertMsg (
  hardening.tlaplusTelemetryOptInVar == "TLAPLUS_ENABLE_STATS"
) "pkgs/tlaplus expects hardening.tlaplusTelemetryOptInVar == TLAPLUS_ENABLE_STATS";

stdenv.mkDerivation {
  pname = "tlaplus";
  inherit version src;

  patches = [ telemetryPatch ];

  nativeBuildInputs = [
    ant
    jdk
  ];

  dontConfigure = true;

  buildPhase = ''
    runHook preBuild

    export JAVA_HOME="${jdk}"
    (
      cd tlatools/org.lamport.tlatools
      ant -f customBuild.xml \
        -Dgit.shortRevision="${shortRev}" \
        -Dgit.tag="${version}" \
        -Dgit.branch=main \
        -DBuild-Rev="${version}" \
        compile
      mkdir -p test-class
      ant -f customBuild.xml \
        -Dgit.shortRevision="${shortRev}" \
        -Dgit.tag="${version}" \
        -Dgit.branch=main \
        -DBuild-Rev="${version}" \
        dist
    )

    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall

    mkdir -p "$out/bin" "$out/share/tlaplus" "$out/share/licenses/tlaplus"
    install -Dm644 tlatools/org.lamport.tlatools/dist/tla2tools.jar "$out/share/tlaplus/tla2tools.jar"
    install -Dm644 "${communityModulesJar}" "$out/share/tlaplus/CommunityModules-deps.jar"
    install -Dm644 LICENSE "$out/share/licenses/tlaplus/LICENSE"

    ${wrapperInstallScript}

    runHook postInstall
  '';

  passthru = {
    inherit
      telemetryPatch
      expectedTelemetryPatchSha256
      patchedEscClasses
      communityModulesJar
      communityModulesVersion
      ;
  };

  meta = {
    description = "TLA+ tools (TLC, SANY, PlusCal, TLATeX, REPL, formatter) with CommunityModules and telemetry disabled by default";
    homepage = "https://lamport.azurewebsites.net/tla/tla.html";
    license = lib.licenses.mit;
    mainProgram = "tlc";
    platforms = formalLib.supportedSystems;
  };
}
