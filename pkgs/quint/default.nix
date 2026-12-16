{
  lib,
  stdenv,
  prev,
  makeWrapper,
  nodejs,
  jdk,
  apalache,
  formalLib,
}:

let
  upstreamQuint = prev.quint;
  quintCli = upstreamQuint.quint-cli;
  quintEvaluator = upstreamQuint.quint-evaluator;
  defaultApalacheVersion = upstreamQuint.apalacheVersion;
in
stdenv.mkDerivation {
  pname = "quint";
  version = upstreamQuint.version;

  dontUnpack = true;
  dontConfigure = true;
  dontBuild = true;
  dontStrip = true;

  nativeBuildInputs = [ makeWrapper ];

  installPhase = ''
    runHook preInstall

    mkdir -p "$out/bin" \
      "$out/share/quint/rust-evaluator-v${quintEvaluator.version}" \
      "$out/share/quint/apalache-dist-${defaultApalacheVersion}" \
      "$out/share/quint/apalache-dist-${apalache.version}" \
      "$out/share/licenses/quint"

    makeWrapper "${nodejs}/bin/node" "$out/bin/quint" \
      --add-flags "${quintCli}/share/quint/dist/src/cli.js" \
      --set QUINT_HOME "$out/share/quint" \
      --prefix PATH : "${lib.makeBinPath [ jdk ]}"

    install -Dm755 "${quintEvaluator}/bin/quint_evaluator" \
      -t "$out/share/quint/rust-evaluator-v${quintEvaluator.version}/"

    # Point Quint's compiled-in default Apalache slot (and the actual Apalache
    # version slot) at our hardened Apalache derivation so Quint never downloads
    # upstream unpatched Apalache and always routes through our hardened launcher
    # and telemetry-patched apalache.jar.
    ln -s "${apalache}" "$out/share/quint/apalache-dist-${defaultApalacheVersion}/apalache"
    if [ "${defaultApalacheVersion}" != "${apalache.version}" ]; then
      ln -s "${apalache}" "$out/share/quint/apalache-dist-${apalache.version}/apalache"
    fi

    install -Dm644 "${upstreamQuint.src}/LICENSE" "$out/share/licenses/quint/LICENSE"

    runHook postInstall
  '';

  passthru = {
    quint-cli = quintCli;
    quint-evaluator = quintEvaluator;
    apalacheDist = apalache;
    apalacheVersion = apalache.version;
    defaultApalacheVersionTag = defaultApalacheVersion;
  };

  meta = upstreamQuint.meta // {
    description = "Formal specification language with TLA+ semantics (wired to hardened Apalache ${apalache.version})";
    mainProgram = "quint";
    platforms = formalLib.supportedSystems;
  };
}
