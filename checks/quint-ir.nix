{
  pkgs,
  formalPackages,
}:

let
  lib = pkgs.lib;
  quint = formalPackages.quint;
  apalache = formalPackages.apalache;
  jdk = pkgs.jdk;

  linuxLdExport =
    if pkgs.stdenv.hostPlatform.isLinux then
      ''export LD_LIBRARY_PATH="${
        lib.makeLibraryPath [ pkgs.stdenv.cc.cc.lib ]
      }''${LD_LIBRARY_PATH:+:''${LD_LIBRARY_PATH}}"''
    else
      "# macOS resolves bundled solver dylibs without LD_LIBRARY_PATH";
in
pkgs.runCommand "formal-nix-quint-ir-check"
  {
    nativeBuildInputs = [
      jdk
      pkgs.python3
    ];
  }
  ''
    set -euo pipefail

    export JAVA_HOME="${jdk}"
    ${linuxLdExport}

    work="$TMPDIR/work"
    home_dir="$work/home"
    spy_src="$work/spy-src/artagon/netspy/NetSpyResolverProvider.java"
    spy_classes="$work/spy-classes"
    probe_dir="$work/probes"
    mkdir -p "$home_dir" "$(dirname "$spy_src")" "$spy_classes/META-INF/services" "$probe_dir"
    export HOME="$home_dir"

    # Compile JEP 418 offline DNS-spy InetAddressResolverProvider.
    cat > "$spy_src" <<'JAVA'
    package artagon.netspy;

    import java.io.IOException;
    import java.net.InetAddress;
    import java.net.UnknownHostException;
    import java.net.spi.InetAddressResolver;
    import java.net.spi.InetAddressResolverProvider;
    import java.nio.charset.StandardCharsets;
    import java.nio.file.Files;
    import java.nio.file.Path;
    import java.nio.file.StandardOpenOption;
    import java.util.Arrays;
    import java.util.stream.Stream;

    public final class NetSpyResolverProvider extends InetAddressResolverProvider {
      private static synchronized void record(final String entry) {
        final String logPath = System.getenv("ARTAGON_NET_SPY_LOG");
        if (logPath == null || logPath.isEmpty()) {
          return;
        }
        try {
          Files.writeString(
              Path.of(logPath),
              entry + "\n",
              StandardCharsets.UTF_8,
              StandardOpenOption.CREATE,
              StandardOpenOption.APPEND);
        } catch (final IOException ignored) {
        }
      }

      @Override
      public InetAddressResolver get(final Configuration configuration) {
        return new InetAddressResolver() {
          @Override
          public Stream<InetAddress> lookupByName(
              final String host, final LookupPolicy lookupPolicy) throws UnknownHostException {
            record("LOOKUP_NAME " + host);
            throw new UnknownHostException("Blocked by artagon net-spy: " + host);
          }

          @Override
          public String lookupByAddress(final byte[] addr) throws UnknownHostException {
            record("LOOKUP_ADDR " + Arrays.toString(addr));
            throw new UnknownHostException("Blocked by artagon net-spy reverse lookup");
          }
        };
      }

      @Override
      public String name() {
        return "Artagon NetSpy InetAddressResolverProvider";
      }
    }
    JAVA
    printf 'artagon.netspy.NetSpyResolverProvider\n' \
      > "$spy_classes/META-INF/services/java.net.spi.InetAddressResolverProvider"
    "${jdk}/bin/javac" --release 18 -d "$spy_classes" "$spy_src"

    # 1. Quint CLI version, typecheck, and simulator run.
    ver_out="$("${quint}/bin/quint" --version)"
    printf '%s\n' "$ver_out" | grep -Fq "${quint.version}"

    cat > "$work/Counter.qnt" <<'QNT'
    module Counter {
      var x: int

      action init = x' = 0

      action step = {
        if (x < 3) {
          x' = x + 1
        } else {
          x' = 0
        }
      }

      val inv = x >= 0 and x <= 3
    }
    QNT

    "${quint}/bin/quint" typecheck "$work/Counter.qnt"
    "${quint}/bin/quint" run --main=Counter --max-samples=10 --max-steps=5 \
      --invariant=inv "$work/Counter.qnt"

    # 2. Verify Quint's bundled Apalache distribution is our hardened Apalache.
    bundled_default="${quint}/share/quint/apalache-dist-${quint.defaultApalacheVersionTag}/apalache"
    bundled_versioned="${quint}/share/quint/apalache-dist-${apalache.version}/apalache"
    test "$(readlink -f "$bundled_default")" = "$(readlink -f "${apalache}")"
    test "$(readlink -f "$bundled_versioned")" = "$(readlink -f "${apalache}")"

    bundled_ver="$("$bundled_default/bin/apalache-mc" version)"
    printf '%s\n' "$bundled_ver" | grep -Fq "${apalache.version}"

    set +e
    bundled_srv_out="$("$bundled_default/bin/apalache-mc" server 2>&1)"
    bundled_srv_rc=$?
    set -e
    test "$bundled_srv_rc" -eq 2
    printf '%s\n' "$bundled_srv_out" | grep -Fq "APALACHE_ALLOW_WILDCARD_BIND=1"

    cat > "$probe_dir/EscProbe.java" <<'JAVA'
    public final class EscProbe {
      public static void main(String[] args) {
        util.ExecutionStatisticsCollector c = new util.ExecutionStatisticsCollector();
        System.out.println("ENABLED=" + c.isEnabled());
      }
    }
    JAVA
    "${jdk}/bin/javac" -cp "$bundled_default/lib/apalache.jar" -d "$probe_dir" "$probe_dir/EscProbe.java"

    dns_log="$work/quint-dns.log"
    export ARTAGON_NET_SPY_LOG="$dns_log"

    esc_out="$("${jdk}/bin/java" -Duser.home="$home_dir" -cp "$spy_classes:$probe_dir:$bundled_default/lib/apalache.jar" EscProbe)"
    printf '%s\n' "$esc_out" | grep -Fq "ENABLED=false"

    # 3. Verify `quint verify` routes through our hardened apalache-mc and fails closed
    # when APALACHE_ALLOW_WILDCARD_BIND is unset (zero download attempts).
    set +e
    verify_out="$("${quint}/bin/quint" verify \
      --server-endpoint=127.0.0.1:18822 \
      --main=Counter --invariant=inv --max-steps=3 \
      "$work/Counter.qnt" 2>&1)"
    verify_rc=$?
    set -e
    test "$verify_rc" -ne 0
    printf '%s\n' "$verify_out" | grep -Fq "APALACHE_ALLOW_WILDCARD_BIND=1"
    if printf '%s\n' "$verify_out" | grep -Fq "Downloading Apalache"; then
      printf 'quint verify unexpectedly attempted to download Apalache:\n%s\n' "$verify_out" >&2
      exit 1
    fi

    # 4. Offline Quint -> Apalache JSON IR exchange (0 DNS hits, zero gRPC server).
    ir_json="$work/Counter.qnt.json"
    "${quint}/bin/quint" compile --target=json \
      --main=Counter --init=init --step=step --invariant=inv \
      "$work/Counter.qnt" > "$ir_json"

    python3 - "$ir_json" <<'PY'
    import json, sys
    from pathlib import Path

    data = json.loads(Path(sys.argv[1]).read_text(encoding="utf-8"))
    assert data.get("modules"), f"expected non-empty Quint IR modules: {list(data)}"
    PY

    # Feed Quint JSON IR directly into Apalache CLI and direct NetSpy JVM check.
    ir_check_out="$("$bundled_default/bin/apalache-mc" check \
      --out-dir="$work/ir-out" --length=3 \
      --init=q::init --next=q::step --inv=q::inv "$ir_json")"
    printf '%s\n' "$ir_check_out" | grep -Fq "The outcome is: NoError"

    mkdir -p "$work/ir-tmp"
    spy_ir_out="$("${jdk}/bin/java" \
      -Duser.home="$home_dir" \
      -Djava.io.tmpdir="$work/ir-tmp" \
      -cp "$spy_classes:$bundled_default/lib/apalache.jar" \
      at.forsyte.apalache.tla.Tool check \
      --out-dir="$work/ir-spy-out" --length=2 \
      --init=q::init --next=q::step --inv=q::inv "$ir_json")"
    printf '%s\n' "$spy_ir_out" | grep -Fq "The outcome is: NoError"

    test ! -e "$dns_log"
    test ! -e "$home_dir/.tlaplus"

    mkdir -p "$out"
    cat > "$out/report.txt" <<EOF
    quint=${quint.version}
    apalache=${apalache.version}
    default_slot=${quint.defaultApalacheVersionTag}
    dns_hits=0
    status=passed
    EOF
  ''
