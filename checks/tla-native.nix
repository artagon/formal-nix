{
  pkgs,
  formalPackages,
}:

let
  manyan = formalPackages.manyan;
  tlaRs = formalPackages.tla-rs;
  tlx = formalPackages.tlaplus-tlx;
  tlauc = formalPackages.tlauc;
in
pkgs.runCommand "formal-nix-tla-native-check"
  {
    nativeBuildInputs = [
      pkgs.python313
    ];
  }
  ''
    set -euo pipefail

    export HOME="$TMPDIR/home"
    mkdir -p "$HOME"

    work="$TMPDIR/specs"
    mkdir -p "$work"

    # Typed DieHard smoke spec (compatible with manyan -lint, BFS, -symbolic, tlx, and tla-rs).
    cat > "$work/DieHard.tla" <<'EOF'
    ---- MODULE DieHard ----
    EXTENDS Naturals
    VARIABLES
      \* @type: Int;
      small,
      \* @type: Int;
      big

    \* @type: (Int, Int) => Int;
    Min(m, n) == IF m < n THEN m ELSE n

    Init == small = 0 /\ big = 0

    Next == \/ small' = 3 /\ big' = big
            \/ big' = 5 /\ small' = small
            \/ small' = 0 /\ big' = big
            \/ big' = 0 /\ small' = small
            \/ LET p == Min(small, 5 - big) IN small' = small - p /\ big' = big + p
            \/ LET p == Min(big, 3 - small) IN big' = big - p /\ small' = small + p

    NotSolved == big # 4
    ====
    EOF

    cat > "$work/DieHard.cfg" <<'EOF'
    INIT Init
    NEXT Next
    INVARIANT NotSolved
    EOF

    # Safe bounded counter spec for positive model-checking assertions.
    cat > "$work/Counter.tla" <<'EOF'
    ---- MODULE Counter ----
    EXTENDS Naturals
    VARIABLES
      \* @type: Int;
      x

    Init == x = 0

    Next == IF x < 3 THEN x' = x + 1 ELSE x' = 0

    TypeOK == x \in {0, 1, 2, 3}
    ====
    EOF

    cat > "$work/Counter.cfg" <<'EOF'
    INIT Init
    NEXT Next
    INVARIANT TypeOK
    EOF

    # ASCII spec exercising TLA+ Unicode symbol roundtrip for tlauc.
    cat > "$work/UnicodeTest.tla" <<'EOF'
    ---- MODULE UnicodeTest ----
    EXTENDS Naturals
    VARIABLES x
    Init == x = 0 /\ x <= 5
    Next == x' \in 0..5 \/ x' = x
    Prop == \A n \in {0, 1} : n >= 0 => n <= 1
    ====
    EOF

    python3 - "${manyan}/bin/manyan" "${tlx}/bin/tlx" "${tlauc}/bin/tlauc" "${tlaRs}/bin/tla" "${tlaRs}/bin/tla-mcp" "$work" <<'PY'
    import json
    import subprocess
    import sys
    from pathlib import Path

    manyan_bin, tlx_bin, tlauc_bin, tla_bin, tla_mcp_bin, work_str = sys.argv[1:7]
    work = Path(work_str)
    diehard_tla = work / "DieHard.tla"
    diehard_cfg = work / "DieHard.cfg"
    counter_tla = work / "Counter.tla"
    counter_cfg = work / "Counter.cfg"
    unicode_src = work / "UnicodeTest.tla"

    def run(argv, cwd=work):
        return subprocess.run(argv, cwd=cwd, text=True, capture_output=True, timeout=60)

    # 1. manyan: -lint, standard BFS check (DieHard violation + Counter pass), and -symbolic.
    r = run([manyan_bin, "-lint", str(diehard_tla)])
    assert r.returncode == 0, f"manyan -lint failed: rc={r.returncode}\n{r.stdout}\n{r.stderr}"

    r = run([manyan_bin, "-config", str(diehard_cfg), str(diehard_tla)])
    combined = r.stdout + r.stderr
    assert r.returncode != 0 and "NotSolved" in combined, (
        f"manyan standard DieHard expected NotSolved violation: rc={r.returncode}\n{combined}"
    )

    r = run([manyan_bin, "-config", str(counter_cfg), str(counter_tla)])
    assert r.returncode == 0, f"manyan Counter expected pass: rc={r.returncode}\n{r.stdout}\n{r.stderr}"

    r = run([manyan_bin, "-symbolic", "-length", "7", "-config", str(diehard_cfg), str(diehard_tla)])
    combined = r.stdout + r.stderr
    assert r.returncode != 0 and "NotSolved" in combined, (
        f"manyan -symbolic DieHard expected NotSolved violation: rc={r.returncode}\n{combined}"
    )

    # 2. tlx: check passing Counter spec and violating DieHard spec without Java.
    r = run([tlx_bin, "check", str(counter_tla), "-config", str(counter_cfg)])
    assert r.returncode == 0, f"tlx check Counter failed: rc={r.returncode}\n{r.stdout}\n{r.stderr}"

    r = run([tlx_bin, "check", str(diehard_tla), "-config", str(diehard_cfg)])
    combined = r.stdout + r.stderr
    assert r.returncode != 0 and "NotSolved" in combined, (
        f"tlx check DieHard expected NotSolved violation: rc={r.returncode}\n{combined}"
    )

    # 3. tlauc: ASCII -> Unicode -> ASCII roundtrip.
    orig_ascii = unicode_src.read_text(encoding="utf-8")
    unicode_out = work / "UnicodeTest.unicode.tla"
    roundtrip_out = work / "UnicodeTest.roundtrip.tla"

    r = run([tlauc_bin, str(unicode_src), "-o", str(unicode_out)])
    assert r.returncode == 0, f"tlauc to-unicode failed: {r.stderr}"
    uni_text = unicode_out.read_text(encoding="utf-8")
    for sym in ("∧", "∨", "∈", "≤", "⇒", "∀"):
        assert sym in uni_text, f"expected Unicode symbol {sym!r} in:\n{uni_text}"

    r = run([tlauc_bin, "--ascii", str(unicode_out), "-o", str(roundtrip_out)])
    assert r.returncode == 0, f"tlauc to-ascii failed: {r.stderr}"
    rt_text = roundtrip_out.read_text(encoding="utf-8")
    assert rt_text == orig_ascii, f"tlauc roundtrip drift:\nORIG:\n{orig_ascii}\nRT:\n{rt_text}"

    # 4. tla-rs: tla --validate + tla-mcp stdio handshake + mandatory budget enforcement.
    r = run([tla_bin, str(counter_tla), "--validate"])
    assert r.returncode == 0, f"tla --validate failed: rc={r.returncode}\n{r.stdout}\n{r.stderr}"

    r = run([tla_mcp_bin, "--version"])
    assert r.returncode == 0 and "0.24.12" in r.stdout, f"tla-mcp --version failed: {r.stdout} {r.stderr}"

    proc = subprocess.Popen(
        [tla_mcp_bin],
        stdin=subprocess.PIPE,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        text=True,
        cwd=work,
    )
    try:
        assert proc.stdin and proc.stdout and proc.stderr

        def rpc(msg):
            proc.stdin.write(json.dumps(msg) + "\n")
            proc.stdin.flush()
            line = proc.stdout.readline()
            assert line, f"tla-mcp closed stdout; stderr={proc.stderr.read()}"
            return json.loads(line)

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
        assert init_resp.get("id") == 1 and "result" in init_resp, f"bad init response: {init_resp}"

        proc.stdin.write(json.dumps({"jsonrpc": "2.0", "method": "notifications/initialized"}) + "\n")
        proc.stdin.flush()

        list_resp = rpc({"jsonrpc": "2.0", "id": 2, "method": "tools/list"})
        tools = {t["name"]: t for t in list_resp["result"]["tools"]}
        for required_tool in ("validate_spec", "list_invariants", "check_spec"):
            assert required_tool in tools, f"missing tool {required_tool}: {sorted(tools)}"

        # Verify schema marks max_states, max_depth, and max_seconds as required on check_spec.
        req_fields = set(tools["check_spec"].get("inputSchema", {}).get("required", []))
        for field in ("max_states", "max_depth", "max_seconds"):
            assert field in req_fields, f"check_spec schema missing required budget field {field}: {req_fields}"

        # Verify check_spec rejects missing max_states / max_depth / max_seconds at call time.
        missing_cases = [
            {"spec_path": str(counter_tla)},
            {"spec_path": str(counter_tla), "max_states": 1000, "max_depth": 20},
            {"spec_path": str(counter_tla), "max_states": 1000, "max_seconds": 10},
            {"spec_path": str(counter_tla), "max_depth": 20, "max_seconds": 10},
        ]
        for idx, args in enumerate(missing_cases, start=10):
            resp = rpc({
                "jsonrpc": "2.0",
                "id": idx,
                "method": "tools/call",
                "params": {"name": "check_spec", "arguments": args},
            })
            is_rejected = ("error" in resp) or bool(resp.get("result", {}).get("isError"))
            assert is_rejected, f"expected check_spec to reject incomplete budget args={args}, got: {resp}"

        # Verify check_spec succeeds when all three budgets are explicitly supplied.
        ok_resp = rpc({
            "jsonrpc": "2.0",
            "id": 20,
            "method": "tools/call",
            "params": {
                "name": "check_spec",
                "arguments": {
                    "spec_path": str(counter_tla),
                    "config_path": str(counter_cfg),
                    "max_states": 1000,
                    "max_depth": 20,
                    "max_seconds": 10,
                },
            },
        })
        assert "error" not in ok_resp and not ok_resp.get("result", {}).get("isError"), (
            f"expected budgeted check_spec to succeed: {ok_resp}"
        )
        content_text = ok_resp["result"]["content"][0]["text"]
        payload = json.loads(content_text)
        assert payload.get("status") == "ok", f"unexpected check_spec payload: {payload}"

        proc.stdin.close()
        stderr = proc.stderr.read()
        rc = proc.wait(timeout=15)
        assert rc == 0, f"tla-mcp exited {rc}; stderr={stderr}"
    finally:
        if proc.poll() is None:
            proc.kill()
            proc.wait(timeout=5)

    print("ALL_TLA_NATIVE_CHECKS_PASSED")
    PY

    mkdir -p "$out"
    cat > "$out/report.txt" <<'EOF'
    manyan=0.29.2
    tla-rs=0.24.12
    tlaplus-tlx=0.3.1
    tlauc=1.1.0
    status=passed
    EOF
  ''
