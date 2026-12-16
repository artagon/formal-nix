{
  pkgs,
  formalPackages,
}:

let
  tlaps = formalPackages.tlaps;
  tlapmMcp = formalPackages.tlapm-mcp;
  jdk = pkgs.jdk;
in
pkgs.runCommand "formal-nix-tla-proof-check"
  {
    nativeBuildInputs = [
      jdk
      pkgs.python3
    ];
  }
  ''
    set -euo pipefail

    export JAVA_HOME="${jdk}"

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

    # 1. Verify license files and `tlapm --config` pointing into the Nix store.
    test -f "${tlaps}/share/licenses/tlaps/LICENSE"
    test -f "${tlaps}/share/tlaps/LICENSES_SUMMARY.txt"
    config_out="$("${tlaps}/bin/tlapm" --config)"
    printf '%s\n' "$config_out" | grep -Fq "${tlaps}/libexec/tlaps"

    # 2. Prove a sample theorem strictly offline with native TLAPM parser.
    safe_dir="$work/safe"
    mkdir -p "$safe_dir"
    cat > "$safe_dir/SimpleProof.tla" <<'TLA'
    ---- MODULE SimpleProof ----
    THEOREM Simple == TRUE
    OBVIOUS
    ====
    TLA

    prove_out="$("${tlaps}/bin/tlapm" --strict --cache-dir "$work/cache" "$safe_dir/SimpleProof.tla" 2>&1)"
    printf '%s\n' "$prove_out" | grep -Eq 'All [0-9]+ obligations? proved'

    # 3. Verify SANY path guard fails closed (exit 2) on spaced, leading-dash, and metachar paths.
    spaced_dir="$work/dir with space"
    mkdir -p "$spaced_dir"
    cp "$safe_dir/SimpleProof.tla" "$spaced_dir/SimpleProof.tla"

    set +e
    spaced_out="$("${tlaps}/bin/tlapm" --parser SANY "$spaced_dir/SimpleProof.tla" 2>&1)"
    spaced_rc=$?
    set -e
    test "$spaced_rc" -eq 2
    printf '%s\n' "$spaced_out" | grep -Fq "refusing --parser SANY"

    set +e
    dash_out="$("${tlaps}/bin/tlapm" --parser=SANY -- -bad.tla 2>&1)"
    dash_rc=$?
    set -e
    test "$dash_rc" -eq 2
    printf '%s\n' "$dash_out" | grep -Fq "refusing --parser SANY"

    set +e
    meta_out="$("${tlaps}/bin/tlapm" --parser SANY "$work/bad;dir/SimpleProof.tla" 2>&1)"
    meta_rc=$?
    set -e
    test "$meta_rc" -eq 2
    printf '%s\n' "$meta_out" | grep -Fq "refusing --parser SANY"

    # 4. Verify safe-path `--parser SANY` and direct ExecutionStatisticsCollector probe
    # on bundled SANY tla2tools.jar record 0 DNS hits and zero $HOME/.tlaplus.
    sany_jar="${tlaps}/libexec/tlaps/lib/tlapm/backends/bin/tla2tools.jar"
    cat > "$probe_dir/EscProbe.java" <<'JAVA'
    public final class EscProbe {
      public static void main(String[] args) {
        util.ExecutionStatisticsCollector c = new util.ExecutionStatisticsCollector();
        System.out.println("ENABLED=" + c.isEnabled());
      }
    }
    JAVA
    "${jdk}/bin/javac" -cp "$sany_jar" -d "$probe_dir" "$probe_dir/EscProbe.java"

    dns_log="$work/tlaps-dns.log"
    export ARTAGON_NET_SPY_LOG="$dns_log"

    esc_out="$("${jdk}/bin/java" -Duser.home="$home_dir" -cp "$spy_classes:$probe_dir:$sany_jar" EscProbe)"
    printf '%s\n' "$esc_out" | grep -Fq "ENABLED=false"

    (
      cd "$safe_dir"
      sany_prove_out="$("${tlaps}/bin/tlapm" --parser SANY --strict \
        --cache-dir "$work/sany-cache" "$safe_dir/SimpleProof.tla" 2>&1)"
      printf '%s\n' "$sany_prove_out" | grep -Eq 'All [0-9]+ obligations? proved'
    )
    test ! -e "$dns_log"
    test ! -e "$home_dir/.tlaplus"

    # 5. Verify tlapm_lsp --stdio and tlapm-mcp stdio JSON-RPC live against tlapm.
    python3 - "${tlaps}/bin/tlapm_lsp" "${tlapmMcp}/bin/tlapm-mcp" "$safe_dir/SimpleProof.tla" "$safe_dir" <<'PY'
    import json
    import os
    import subprocess
    import sys

    lsp_bin, mcp_bin, spec_file, work_dir = sys.argv[1:5]

    # --- tlapm_lsp --stdio ---
    def lsp_frame(payload):
        body = json.dumps(payload).encode("utf-8")
        return f"Content-Length: {len(body)}\r\n\r\n".encode("ascii") + body

    def lsp_read(stream):
        headers = b""
        while not headers.endswith(b"\r\n\r\n"):
            ch = stream.read(1)
            assert ch, f"tlapm_lsp closed stdout while reading headers: {headers!r}"
            headers += ch
        length = None
        for line in headers.decode("ascii").split("\r\n"):
            if line.lower().startswith("content-length:"):
                length = int(line.split(":", 1)[1].strip())
        assert length is not None, f"missing Content-Length in headers: {headers!r}"
        body = stream.read(length)
        return json.loads(body.decode("utf-8"))

    lsp = subprocess.Popen(
        [lsp_bin, "--stdio"],
        stdin=subprocess.PIPE,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        cwd=work_dir,
    )
    try:
        assert lsp.stdin and lsp.stdout and lsp.stderr
        lsp.stdin.write(lsp_frame({
            "jsonrpc": "2.0",
            "id": 1,
            "method": "initialize",
            "params": {"processId": None, "rootUri": None, "capabilities": {}},
        }))
        lsp.stdin.flush()
        init_resp = lsp_read(lsp.stdout)
        assert init_resp.get("id") == 1 and "result" in init_resp, f"bad LSP init: {init_resp}"
        server_info = init_resp["result"].get("serverInfo", {})
        assert server_info.get("name") == "tlapm-lsp", f"unexpected serverInfo: {server_info}"

        lsp.stdin.write(lsp_frame({"jsonrpc": "2.0", "id": 2, "method": "shutdown"}))
        lsp.stdin.write(lsp_frame({"jsonrpc": "2.0", "method": "exit"}))
        lsp.stdin.flush()
        lsp.stdin.close()
        rc = lsp.wait(timeout=20)
        stderr = lsp.stderr.read().decode(errors="replace")
        # Upstream tlapm_lsp logs `+CONN: Shutdown` on shutdown without emitting
        # a JSON-RPC reply, then exits with Eio End_of_file (Cmdliner 125) on EOF.
        assert rc == 0 or (rc == 125 and "CONN: Shutdown" in stderr), (
            f"tlapm_lsp unexpected exit {rc}; stderr={stderr}"
        )
    finally:
        if lsp.poll() is None:
            lsp.kill()
            lsp.wait(timeout=5)

    # --- tlapm-mcp stdio JSON-RPC (with stripped PATH proving wrapper injects tlaps/bin) ---
    mcp_env = {k: v for k, v in os.environ.items() if k != "PATH"}
    mcp_env["PATH"] = "/usr/bin:/bin"

    mcp = subprocess.Popen(
        [mcp_bin],
        stdin=subprocess.PIPE,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        text=True,
        cwd=work_dir,
        env=mcp_env,
    )
    try:
        assert mcp.stdin and mcp.stdout and mcp.stderr

        def rpc(msg):
            mcp.stdin.write(json.dumps(msg) + "\n")
            mcp.stdin.flush()
            while True:
                line = mcp.stdout.readline()
                assert line, f"tlapm-mcp closed stdout; stderr={mcp.stderr.read()}"
                parsed = json.loads(line)
                if "id" not in parsed:
                    # Skip asynchronous server notifications (e.g. notifications/tools/list_changed).
                    continue
                assert parsed.get("id") == msg["id"], f"out-of-order RPC reply: {parsed} != {msg['id']}"
                return parsed

        init_resp = rpc({
            "jsonrpc": "2.0",
            "id": 1,
            "method": "initialize",
            "params": {
                "protocolVersion": "2025-06-18",
                "capabilities": {},
                "clientInfo": {"name": "formal-nix-check", "version": "1"},
            },
        })
        assert init_resp.get("id") == 1 and "result" in init_resp, f"bad MCP init: {init_resp}"

        mcp.stdin.write(json.dumps({"jsonrpc": "2.0", "method": "notifications/initialized"}) + "\n")
        mcp.stdin.flush()

        list_resp = rpc({"jsonrpc": "2.0", "id": 2, "method": "tools/list"})
        tool_names = [t["name"] for t in list_resp["result"]["tools"]]
        assert "check" in tool_names and "prove" in tool_names, f"missing tools: {tool_names}"

        check_resp = rpc({
            "jsonrpc": "2.0",
            "id": 3,
            "method": "tools/call",
            "params": {"name": "check", "arguments": {"module": spec_file}},
        })
        assert "error" not in check_resp and not check_resp.get("result", {}).get("isError"), (
            f"tlapm-mcp check failed: {check_resp}"
        )
        check_payload = json.loads(check_resp["result"]["content"][0]["text"])
        assert check_payload.get("success") is True, f"expected check success=true, got: {check_payload}"

        prove_resp = rpc({
            "jsonrpc": "2.0",
            "id": 4,
            "method": "tools/call",
            "params": {"name": "prove", "arguments": {"module": spec_file, "from": 2, "to": 3, "cached": False}},
        })
        assert "error" not in prove_resp and not prove_resp.get("result", {}).get("isError"), (
            f"tlapm-mcp prove failed: {prove_resp}"
        )
        prove_payload = json.loads(prove_resp["result"]["content"][0]["text"])
        assert prove_payload.get("success") is True and prove_payload.get("obligation_count", 0) >= 1, (
            f"expected prove success=true with >=1 obligation, got: {prove_payload}"
        )

        mcp.stdin.close()
        stderr = mcp.stderr.read()
        rc = mcp.wait(timeout=20)
        assert rc == 0 or (rc == 1 and "server is closing: EOF" in stderr), (
            f"tlapm-mcp unexpected exit {rc}; stderr={stderr}"
        )
    finally:
        if mcp.poll() is None:
            mcp.kill()
            mcp.wait(timeout=5)

    print("ALL_TLA_PROOF_LSP_MCP_CHECKS_PASSED")
    PY

    mkdir -p "$out"
    cat > "$out/report.txt" <<EOF
    tlaps=${tlaps.version}
    tlapm_mcp=${tlapmMcp.version}
    dns_hits=0
    status=passed
    EOF
  ''
