{
  lib,
  buildGoModule,
  fetchurl,
  makeWrapper,
  tlaps,
  formalLib,
}:

let
  version = "0.0.2";
in
buildGoModule {
  pname = "tlapm-mcp";
  inherit version;

  src = fetchurl {
    url = "https://github.com/marco6/tlapm-mcp/archive/refs/tags/v${version}.tar.gz";
    hash = "sha256-3ejcmNvQF3nPjgjB4LqNMdg964ATX1RcNTQWVfmqvzA=";
  };

  vendorHash = "sha256-ThX344y+rPdO2UMI9gTaM2mEC3Q49RcYTGlrg4bNDnE=";

  subPackages = [ "cmd/tlapm-mcp" ];

  ldflags = [
    "-s"
    "-w"
  ];

  nativeBuildInputs = [ makeWrapper ];

  # Integration tests require a live tlapm installation; exercised in checks/tla-proof.nix.
  doCheck = false;

  postInstall = ''
    install -Dm644 LICENSE "$out/share/licenses/tlapm-mcp/LICENSE"
    wrapProgram "$out/bin/tlapm-mcp" \
      --prefix PATH : "${lib.makeBinPath [ tlaps ]}"
  '';

  passthru = {
    inherit tlaps;
  };

  meta = {
    description = "Local stdio MCP server for TLAPS TLA+ proof checking and strict proving";
    homepage = "https://github.com/marco6/tlapm-mcp";
    license = lib.licenses.mit;
    mainProgram = "tlapm-mcp";
    platforms = formalLib.supportedSystems;
  };
}
