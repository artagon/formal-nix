{
  lib,
  stdenv,
  fetchFromGitHub,
}:

let
  shlibExt = stdenv.hostPlatform.extensions.sharedLibrary;
  shlibName = "libtree-sitter-quint${shlibExt}";
in
stdenv.mkDerivation (finalAttrs: {
  pname = "tree-sitter-quint";
  version = "0.34.0";

  src = fetchFromGitHub {
    owner = "LegacyCodeHQ";
    repo = "tree-sitter-quint";
    tag = "v${finalAttrs.version}";
    hash = "sha256-Yy1MY74fbjT21cytvoAxedpwd18p8nMTfaqcPEMcykU=";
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
      src/parser.c src/scanner.c \
      -o "build/${shlibName}"
    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall
    install -Dm755 "build/${shlibName}" "$out/lib/${shlibName}"
    ln -s "lib/${shlibName}" "$out/parser"

    mkdir -p "$out/share/${finalAttrs.pname}"
    for f in LICENSE NOTICE README.md grammar.js tree-sitter.json; do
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
    languageName = "quint";
    astGrepLanguage = "quint";
    languageSymbol = "tree_sitter_quint";
    libraryPath = "lib/${shlibName}";
    extensions = [
      "qnt"
      "quint"
    ];
    expandoChar = "_";
  };

  meta = {
    description = "Tree-sitter ABI 15 grammar for the Quint specification language";
    homepage = "https://github.com/LegacyCodeHQ/tree-sitter-quint";
    license = lib.licenses.asl20;
    platforms = [
      "aarch64-darwin"
      "aarch64-linux"
      "x86_64-linux"
    ];
  };
})
