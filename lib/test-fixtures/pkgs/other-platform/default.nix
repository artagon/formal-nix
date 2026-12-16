{ lib, runCommand }:

runCommand "other-platform"
  {
    pname = "other-platform";
    version = "0.0.1";
    meta = {
      description = "Synthetic package restricted to an unsupported test platform";
      license = lib.licenses.mit;
      platforms = [ "riscv64-linux" ];
    };
  }
  ''
    mkdir -p "$out"
  ''
