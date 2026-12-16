{
  pkgs,
  formalPackages,
}:

let
  lib = pkgs.lib;
  tlaplus = formalPackages.tlaplus;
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
pkgs.runCommand "formal-nix-tla-jvm-check"
  {
    nativeBuildInputs = [
      jdk
      pkgs.python3
    ]
    ++ lib.optionals pkgs.stdenv.hostPlatform.isDarwin [ pkgs.darwin.cctools ]
    ++ lib.optionals pkgs.stdenv.hostPlatform.isLinux [ pkgs.binutils-unwrapped ];
  }
  ''
    set -euo pipefail

    export JAVA_HOME="${jdk}"
    ${linuxLdExport}

    work="$TMPDIR/work"
    spy_src="$work/spy-src/artagon/netspy/NetSpyResolverProvider.java"
    spy_classes="$work/spy-classes"
    mkdir -p "$(dirname "$spy_src")" "$spy_classes/META-INF/services"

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
      private static String resolveLogPath() {
        final String prop = System.getProperty("artagon.netspy.log");
        if (prop != null && !prop.isEmpty()) {
          return prop;
        }
        return System.getenv("ARTAGON_NET_SPY_LOG");
      }

      private static synchronized void record(final String entry) {
        final String logPath = resolveLogPath();
        if (logPath == null || logPath.isEmpty()) {
          return;
        }
        try {
          final Path path = Path.of(logPath);
          final Path parent = path.getParent();
          if (parent != null) {
            Files.createDirectories(parent);
          }
          Files.writeString(
              path,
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

    # Self-test NetSpyResolverProvider to guarantee lookups are genuinely intercepted.
    probe_dir="$work/probes"
    mkdir -p "$probe_dir"
    cat > "$probe_dir/SpySelfTest.java" <<'JAVA'
    import java.net.InetAddress;
    import java.net.UnknownHostException;
    public final class SpySelfTest {
      public static void main(String[] args) {
        try {
          InetAddress.getByName("dns-spy-selftest.invalid");
          System.exit(1);
        } catch (UnknownHostException expected) {
          System.out.println("SPY_BLOCKED_OK");
        }
      }
    }
    JAVA
    "${jdk}/bin/javac" -d "$probe_dir" "$probe_dir/SpySelfTest.java"
    selftest_log="$work/selftest-dns.log"
    ARTAGON_NET_SPY_LOG="$selftest_log" \
      "${jdk}/bin/java" -cp "$spy_classes:$probe_dir" SpySelfTest | grep -Fq "SPY_BLOCKED_OK"
    grep -Fq "LOOKUP_NAME dns-spy-selftest.invalid" "$selftest_log"

    # Compile ExecutionStatisticsCollector telemetry probe.
    cat > "$probe_dir/EscProbe.java" <<'JAVA'
    public final class EscProbe {
      public static void main(String[] args) {
        util.ExecutionStatisticsCollector c = new util.ExecutionStatisticsCollector();
        System.out.println("ENABLED=" + c.isEnabled());
      }
    }
    JAVA
    "${jdk}/bin/javac" -cp "${tlaplus}/share/tlaplus/tla2tools.jar" -d "$probe_dir" "$probe_dir/EscProbe.java"

    # 1. TLA+ tools (tlc, tlasany, tlarepl, tlafmt-java) with CommunityModules + 0 DNS hits.
    home_tlaplus="$work/home-tlaplus"
    home_tlarepl="$work/home-tlarepl"
    mkdir -p "$home_tlaplus" "$home_tlarepl"
    tlaplus_dns_log="$work/tlaplus-dns.log"

    cat > "$work/CommunitySmoke.tla" <<'TLA'
    ---- MODULE CommunitySmoke ----
    EXTENDS Naturals, Sequences, SequencesExt
    VARIABLE s
    Init == s = <<1, 2>>
    Next == s' = Reverse(s)
    Inv == Len(s) = 2 /\ Head(Reverse(s)) \in {1, 2}
    ====
    TLA
    cat > "$work/CommunitySmoke.cfg" <<'CFG'
    INIT Init
    NEXT Next
    INVARIANT Inv
    CFG

    (
      export HOME="$home_tlaplus"
      export ARTAGON_NET_SPY_LOG="$tlaplus_dns_log"
      export TLA_LIBRARY="$spy_classes"
      cd "$work"

      echo "[tla-jvm] running tlasany"
      "${tlaplus}/bin/tlasany" "$work/CommunitySmoke.tla"

      echo "[tla-jvm] running tlc"
      tlc_out="$("${tlaplus}/bin/tlc" -deadlock -workers 1 -metadir "$work/tlc-meta" \
        -config "$work/CommunitySmoke.cfg" "$work/CommunitySmoke.tla")"
      printf '%s\n' "$tlc_out" | grep -Fq "Model checking completed. No error has been found."

      echo "[tla-jvm] running tlarepl"
      repl_out="$(printf '1 + 2\n' | HOME="$home_tlarepl" "${tlaplus}/bin/tlarepl" 2>&1)"
      printf '%s\n' "$repl_out" | grep -Fq "3"

      echo "[tla-jvm] running tlafmt-java"
      fmt_out="$("${tlaplus}/bin/tlafmt-java" --help 2>&1)"
      printf '%s\n' "$fmt_out" | grep -Fq "TLA+ formatter"

      echo "[tla-jvm] running EscProbe on tlaplus"
      esc_out="$("${jdk}/bin/java" -Duser.home="$home_tlaplus" -cp "$spy_classes:$probe_dir:${tlaplus}/share/tlaplus/tla2tools.jar" EscProbe)"
      printf '%s\n' "$esc_out" | grep -Fq "ENABLED=false"
    )
    echo "[tla-jvm] verifying zero DNS hits and no .tlaplus dir for tlaplus"
    if [ -e "$tlaplus_dns_log" ]; then
      echo "[tla-jvm] UNEXPECTED DNS LOG:" >&2
      cat "$tlaplus_dns_log" >&2
      exit 1
    fi
    test ! -e "$home_tlaplus/.tlaplus"
    test ! -e "$home_tlarepl/.tlaplus/esc.txt"

    # 2. Apalache (version, fail-closed server, --help, Z3 check, direct NetSpy check).
    home_apalache="$work/home-apalache"
    mkdir -p "$home_apalache"
    apalache_dns_log="$work/apalache-dns.log"

    cat > "$work/Counter.tla" <<'TLA'
    ---- MODULE Counter ----
    EXTENDS Integers
    VARIABLE
      \* @type: Int;
      x
    Init == x = 0
    Next == IF x < 3 THEN x' = x + 1 ELSE x' = 0
    TypeOK == x >= 0 /\ x <= 3
    ====
    TLA

    (
      export HOME="$home_apalache"
      export ARTAGON_NET_SPY_LOG="$apalache_dns_log"

      echo "[tla-jvm] running apalache version, server refusal, --help, check"
      ver_out="$("${apalache}/bin/apalache-mc" version)"
      printf '%s\n' "$ver_out" | grep -Fq "${apalache.version}"

      # Fail-closed server refusal (exact exit 2)
      set +e
      server_out="$("${apalache}/bin/apalache-mc" server 2>&1)"
      server_rc=$?
      set -e
      test "$server_rc" -eq 2
      printf '%s\n' "$server_out" | grep -Fq "APALACHE_ALLOW_WILDCARD_BIND=1"

      # Help subcommand (`help` and `help server`) exits 0
      help_out="$("${apalache}/bin/apalache-mc" help 2>&1)"
      printf '%s\n' "$help_out" | grep -Fq "check"
      help_srv_out="$("${apalache}/bin/apalache-mc" help server 2>&1)"
      printf '%s\n' "$help_srv_out" | grep -Fq "server"

      # Wrapper check exercising bundled Z3
      check_out="$("${apalache}/bin/apalache-mc" check \
        --out-dir="$work/apalache-out" --length=3 --inv=TypeOK "$work/Counter.tla")"
      printf '%s\n' "$check_out" | grep -Fq "The outcome is: NoError"

      # Direct JVM invocation with NetSpy on classpath proves 0 DNS hits
      mkdir -p "$work/apalache-tmp"
      spy_check_out="$("${jdk}/bin/java" \
        -Duser.home="$home_apalache" \
        -Djava.io.tmpdir="$work/apalache-tmp" \
        -cp "$spy_classes:${apalache}/lib/apalache.jar" \
        at.forsyte.apalache.tla.Tool check \
        --out-dir="$work/apalache-spy-out" --length=2 --inv=TypeOK "$work/Counter.tla")"
      printf '%s\n' "$spy_check_out" | grep -Fq "The outcome is: NoError"

      esc_out="$("${jdk}/bin/java" -Duser.home="$home_apalache" -cp "$spy_classes:$probe_dir:${apalache}/lib/apalache.jar" EscProbe)"
      printf '%s\n' "$esc_out" | grep -Fq "ENABLED=false"
    )
    echo "[tla-jvm] verifying zero DNS hits and no .tlaplus dir for apalache"
    if [ -e "$apalache_dns_log" ]; then
      echo "[tla-jvm] UNEXPECTED APALACHE DNS LOG:" >&2
      cat "$apalache_dns_log" >&2
      exit 1
    fi
    test ! -e "$home_apalache/.tlaplus"

    echo "[tla-jvm] running solver notice and linkage audit"
    notices="${apalache}/share/apalache/SOLVER_NOTICES.txt"
    test -f "$notices"
    grep -Fq "${apalache.expectedZ3}" "$notices"
    grep -Fq "${apalache.expectedCvc5}" "$notices"
    grep -Fq "z3-turnkey" "$notices"
    grep -Fq "cvc5" "$notices"

    audit_dir="$work/solver-audit"
    mkdir -p "$audit_dir"
    python3 - "${apalache}/lib/apalache.jar" "$audit_dir" \
      "${apalache.expectedZ3}" "${apalache.expectedCvc5}" <<'PY'
    import sys
    import zipfile
    from pathlib import Path

    jar_path, out_dir, z3_entry, cvc5_entry = sys.argv[1:5]
    out = Path(out_dir)
    with zipfile.ZipFile(jar_path, "r") as zf:
        for name, target in ((z3_entry, "host-z3"), (cvc5_entry, "host-cvc5")):
            data = zf.read(name)
            assert len(data) > 0, f"empty solver library entry: {name}"
            (out / target).write_bytes(data)
    PY

    ${
      if pkgs.stdenv.hostPlatform.isDarwin then
        ''
          for libfile in "$audit_dir/host-z3" "$audit_dir/host-cvc5"; do
            deps="$(otool -L "$libfile")"
            printf '%s\n' "$deps" | grep -Eq '/usr/lib/libSystem\.B\.dylib'
            if printf '%s\n' "$deps" | grep -Eq '(/opt/homebrew|/usr/local|/nix/store)'; then
              printf 'Unexpected non-system dylib dependency in %s:\n%s\n' "$libfile" "$deps" >&2
              exit 1
            fi
          done
        ''
      else
        ''
          for libfile in "$audit_dir/host-z3" "$audit_dir/host-cvc5"; do
            deps="$(readelf -d "$libfile")"
            printf '%s\n' "$deps" | grep -Fq 'NEEDED'
            printf '%s\n' "$deps" | grep -Fq 'libstdc++.so.6'
            printf '%s\n' "$deps" | grep -Fq 'libc.so.6'
          done
        ''
    }

    mkdir -p "$out"
    cat > "$out/report.txt" <<EOF
    tlaplus=${tlaplus.version}
    apalache=${apalache.version}
    expected_z3=${apalache.expectedZ3}
    expected_cvc5=${apalache.expectedCvc5}
    dns_hits=0
    status=passed
    EOF
  ''
