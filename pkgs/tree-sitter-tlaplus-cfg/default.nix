{
  lib,
  stdenv,
  fetchFromGitHub,
}:

let
  shlibExt = stdenv.hostPlatform.extensions.sharedLibrary;
  shlibName = "libtree-sitter-tlaplus-cfg${shlibExt}";
in
stdenv.mkDerivation (finalAttrs: {
  pname = "tree-sitter-tlaplus-cfg";
  version = "0.1.0-20260215";

  src = fetchFromGitHub {
    owner = "Akanoa";
    repo = "tree-sitter-tlaplus-cfg";
    rev = "afc588ce622ad71ab0bd08f6dd4e0b80bc8beb9c";
    hash = "sha256-otLnR+NFhImIwlfaRRZ6esFgLSS85MRnKSzbDXdkJvU=";
  };

  dontConfigure = true;

  buildPhase = ''
    runHook preBuild
    mkdir -p build
    "$CC" -std=c11 -O2 -fPIC -Isrc \
      ${
        if stdenv.hostPlatform.isDarwin then
          ''-dynamiclib -Wl,-install_name,"$out/lib/${shlibName}"''
        else
          ''-shared -Wl,-soname,"${shlibName}"''
      } \
      src/parser.c \
      -o "build/${shlibName}"
    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall
    install -Dm755 "build/${shlibName}" "$out/lib/${shlibName}"
    ln -s "lib/${shlibName}" "$out/parser"

    mkdir -p "$out/share/${finalAttrs.pname}"
    for f in LICENSE README.md grammar.js tree-sitter.json; do
      if [ -f "$f" ]; then
        install -Dm644 "$f" "$out/share/${finalAttrs.pname}/$f"
      fi
    done
    if [ -d queries ]; then
      cp -r queries "$out/share/${finalAttrs.pname}/queries"
      ln -s "share/${finalAttrs.pname}/queries" "$out/queries"
    fi
    if [ -f "$out/share/${finalAttrs.pname}/tree-sitter.json" ]; then
      ln -s "share/${finalAttrs.pname}/tree-sitter.json" "$out/tree-sitter.json"
    fi
    runHook postInstall
  '';

  passthru = {
    languageName = "tlaplus_cfg";
    astGrepLanguage = "tlapluscfg";
    languageSymbol = "tree_sitter_tlaplus_cfg";
    libraryPath = "lib/${shlibName}";
    extensions = [ "cfg" ];
    expandoChar = "_";
  };

  meta = {
    description = "Tree-sitter grammar for TLA+ TLC configuration (.cfg) files";
    homepage = "https://github.com/Akanoa/tree-sitter-tlaplus-cfg";
    license = lib.licenses.bsd3;
    platforms = [
      "aarch64-darwin"
      "aarch64-linux"
      "x86_64-linux"
    ];
  };
})
