{
  lib,
  runCommand,
  hello-free,
}:

runCommand "hello-dependent"
  {
    pname = "hello-dependent";
    version = "0.0.1";
    meta = {
      description = "Synthetic fixture depending on a sibling overlay package";
      license = lib.licenses.mit;
      platforms = lib.platforms.all;
    };
  }
  ''
    mkdir -p "$out"
    cp "${hello-free}/status" "$out/status"
  ''
