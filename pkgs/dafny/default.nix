{
  lib,
  stdenv,
  bash,
  coreutils,
  buildDotnetModule,
  dotnetCorePackages,
  fetchFromGitHub,
  jdk,
  z3_4_16,
  hardening,
  formalLib,
}:

let
  pinnedRev = "3d72786e27212e989b2a0e1d0ebbe7870269b17d";
  pinnedZ3Version = hardening.dafnyZ3Version;
  dotnetSdk = dotnetCorePackages.sdk_10_0;
  dotnetRuntime = dotnetCorePackages.runtime_10_0;
  linuxLdLibraryPath =
    if stdenv.hostPlatform.isLinux then
      ''export LD_LIBRARY_PATH="${dotnetSdk.icu}/lib''${LD_LIBRARY_PATH:+:''${LD_LIBRARY_PATH}}"''
    else
      "# macOS resolves ICU without LD_LIBRARY_PATH";
in
assert lib.assertMsg (
  pinnedZ3Version == "4.16.0"
) "pkgs/dafny expects DefaultZ3Version 4.16.0 matching hardening.dafnyZ3Version";

buildDotnetModule {
  pname = "dafny";
  version = "4.11.1-unstable-2026-12-16";

  src = fetchFromGitHub {
    owner = "dafny-lang";
    repo = "dafny";
    rev = pinnedRev;
    hash = "sha256-dB3zXgc4J70vCPOos1ObHiiuP2RF2TnTUis9IK4Zph4=";
  };

  dotnet-sdk = dotnetSdk;
  dotnet-runtime = dotnetRuntime;

  nativeBuildInputs = [ jdk ];

  nugetDeps = ./deps.json;

  # Build the Dafny CLI project; it transitively builds and publishes
  # DafnyDriver, DafnyCore, DafnyPipeline (incl. DafnyRuntime.jar via javac),
  # DafnyLanguageServer, DafnyTestGeneration, and DafnyRuntime (netstandard2.0).
  projectFile = [
    "Source/Dafny/Dafny.csproj"
  ];

  # We install a single hardened Bash wrapper at $out/bin/dafny in postInstall.
  executables = [ ];

  postPatch = ''
    # Fix case mismatch in RunCoco Inputs for case-sensitive Linux filesystems.
    substituteInPlace Source/DafnyCore/DafnyCore.csproj \
      --replace-fail '$(ProjectDir)/CoCo/Parser.frame' '$(ProjectDir)Coco/Parser.frame' \
      --replace-fail '$(ProjectDir)/CoCo/Scanner.frame' '$(ProjectDir)Coco/Scanner.frame' \
      --replace-fail '$(ProjectDir)/Coco/Copyright.frame' '$(ProjectDir)Coco/Copyright.frame'

    # Fail fast if upstream DefaultZ3Version drifts from hardening.dafnyZ3Version.
    grep -Fq 'DefaultZ3Version = "${pinnedZ3Version}";' Source/DafnyCore/DafnyOptions.cs
  '';

  postInstall = ''
    mkdir -p "$out/lib/dafny/z3/bin" "$out/bin"
    ln -s "${z3_4_16}/bin/z3" "$out/lib/dafny/z3/bin/z3-${pinnedZ3Version}"

    install -Dm644 LICENSE.txt "$out/share/licenses/dafny/LICENSE.txt"

    substitute ${./wrapper.sh} "$out/bin/dafny" \
      --replace-fail '@bash@' '${bash}' \
      --replace-fail '@coreutils@' '${coreutils}' \
      --replace-fail '@dotnetTelemetryOptOut@' '${hardening.dotnetEnv.DOTNET_CLI_TELEMETRY_OPTOUT}' \
      --replace-fail '@dotnetNoLogo@' '${hardening.dotnetEnv.DOTNET_NOLOGO}' \
      --replace-fail '@dotnetRuntime@' '${dotnetRuntime}' \
      --replace-fail '@linuxLdLibraryPath@' '${linuxLdLibraryPath}' \
      --replace-fail '@out@' "$out" \
      --replace-fail '@z3Version@' '${pinnedZ3Version}'
    chmod 0755 "$out/bin/dafny"
  '';

  passthru = {
    inherit pinnedRev;
    z3 = z3_4_16;
  };

  meta = {
    description = "Verification-aware programming language (.NET 10, pinned Z3 ${pinnedZ3Version})";
    mainProgram = "dafny";
    homepage = "https://dafny.org/";
    changelog = "https://github.com/dafny-lang/dafny/releases";
    license = lib.licenses.mit;
    platforms = formalLib.supportedSystems;
  };
}
