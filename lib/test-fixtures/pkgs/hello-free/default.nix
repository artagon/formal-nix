{ lib, runCommand }:

runCommand "hello-free"
  {
    pname = "hello-free";
    version = "0.0.1";
    meta = {
      description = "Synthetic free fixture package";
      license = lib.licenses.mit;
      platforms = lib.platforms.all;
    };
  }
  ''
    mkdir -p "$out"
    echo "ok" > "$out/status"
  ''
