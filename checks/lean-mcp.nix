{
  pkgs,
  formalPackages,
  hardening,
}:

let
  leanLspMcp = formalPackages.lean-lsp-mcp;
  leanProbe = formalPackages.lean-probe;
  remoteToolsJson = builtins.toJSON hardening.leanLspRemoteTools;
in
pkgs.runCommand "formal-nix-lean-mcp-check"
  {
    nativeBuildInputs = [
      pkgs.python313
      pkgs.bash
    ];
  }
  ''
    set -euo pipefail

    export HOME="$TMPDIR/empty-home"
    export XDG_CACHE_HOME="$HOME/.cache"
    export XDG_CONFIG_HOME="$HOME/.config"
    export XDG_DATA_HOME="$HOME/.local/share"
    export XDG_STATE_HOME="$HOME/.local/state"
    mkdir -p "$HOME"

    python3 - "${leanLspMcp}" "${leanProbe}" '${remoteToolsJson}' "$TMPDIR" <<'PY'
    import json
    import os
    import shutil
    import stat
    import subprocess
    import sys
    from pathlib import Path

    lean_lsp_root = Path(sys.argv[1])
    lean_probe_root = Path(sys.argv[2])
    remote_tools = json.loads(sys.argv[3])
    tmpdir = Path(sys.argv[4])

    lean_lsp_bin = str(lean_lsp_root / "bin" / "lean-lsp-mcp")
    lean_probe_bin = str(lean_probe_root / "bin" / "lean-probe")

    base_env = os.environ.copy()
    for k in (
        "HOMEBREW_LEAN_LSP_MCP_REMOTE_SEARCH",
        "LEAN_LSP_MCP_REMOTE_SEARCH",
        "HOMEBREW_LEAN_LSP_MCP_ALLOW_NON_LOOPBACK",
        "LEAN_LSP_MCP_ALLOW_NON_LOOPBACK",
        "LEAN_MCP_DISABLED_TOOLS",
        "LEAN_LOOGLE_LOCAL_ONLY",
        "LEAN_PROBE_AUTO_BUILD",
        "LEAN_PROBE_ALLOW_REPL_DOWNLOAD",
        "LEAN_PROBE_LOCAL_REPL_PATH",
        "LEAN_PROBE_LAKE_PATH",
    ):
        base_env.pop(k, None)

    def run_cmd(argv, extra_env=None, stdin_data=None):
        env = base_env.copy()
        if extra_env:
            env.update(extra_env)
        return subprocess.run(
            argv,
            input=stdin_data,
            text=True,
            capture_output=True,
            env=env,
            timeout=30,
        )

    def lsp_list_tools(extra_args=None, extra_env=None):
        env = base_env.copy()
        if extra_env:
            env.update(extra_env)
        proc = subprocess.Popen(
            [lean_lsp_bin, *(extra_args or [])],
            stdin=subprocess.PIPE,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
            env=env,
        )
        try:
            init_req = json.dumps({
                "jsonrpc": "2.0",
                "id": 1,
                "method": "initialize",
                "params": {
                    "protocolVersion": "2025-06-18",
                    "capabilities": {},
                    "clientInfo": {"name": "formal-nix-check", "version": "1"},
                },
            })
            inited = json.dumps({"jsonrpc": "2.0", "method": "notifications/initialized"})
            list_req = json.dumps({"jsonrpc": "2.0", "id": 2, "method": "tools/list"})

            assert proc.stdin and proc.stdout and proc.stderr
            proc.stdin.write(init_req + "\n")
            proc.stdin.flush()
            init_line = proc.stdout.readline()
            assert init_line, f"lean-lsp-mcp closed stdout before initialize; stderr={proc.stderr.read()}"
            init_msg = json.loads(init_line)
            assert init_msg["id"] == 1, f"unexpected initialize response: {init_msg}"

            proc.stdin.write(inited + "\n" + list_req + "\n")
            proc.stdin.flush()
            list_line = proc.stdout.readline()
            assert list_line, f"lean-lsp-mcp closed stdout before tools/list; stderr={proc.stderr.read()}"
            list_msg = json.loads(list_line)
            assert list_msg["id"] == 2, f"unexpected tools/list response: {list_msg}"

            proc.stdin.close()
            stderr = proc.stderr.read()
            proc.wait(timeout=15)
            tools = [t["name"] for t in list_msg["result"]["tools"]]
            return tools, stderr
        finally:
            if proc.poll() is None:
                proc.kill()
                proc.wait(timeout=5)

    # =========================================================================
    # Part 1: lean-lsp-mcp hardening & MCP stdio tests
    # =========================================================================
    r = run_cmd([lean_lsp_bin, "--help"])
    assert r.returncode == 0, f"--help failed: {r.stderr}"
    assert "--host" in r.stdout and "--transport" in r.stdout

    r = run_cmd([lean_lsp_bin, "--version"])
    assert r.returncode == 0 and "0.33.0" in r.stdout, f"--version failed: {r.stdout} {r.stderr}"

    # 1. Default & empty/bogus env: remote tools disabled, LEAN_LOOGLE_LOCAL_ONLY forced.
    for env in (
        {},
        {"LEAN_LOOGLE_LOCAL_ONLY": "bogus"},
        {"LEAN_MCP_DISABLED_TOOLS": ""},
    ):
        tools, _ = lsp_list_tools(extra_env=env)
        assert "lean_goal" in tools and "lean_local_search" in tools, f"missing core tools: {tools}"
        for rt in remote_tools:
            assert rt not in tools, f"remote tool {rt} leaked under env={env}: {tools}"

    # 2. Partial & malformed/whitespace env unioned cleanly without globbing.
    tools, _ = lsp_list_tools(extra_env={"LEAN_MCP_DISABLED_TOOLS": "lean_loogle, lean_build"})
    assert "lean_goal" in tools and "lean_build" not in tools
    for rt in remote_tools:
        assert rt not in tools

    tools, _ = lsp_list_tools(
        extra_env={"LEAN_MCP_DISABLED_TOOLS": " , lean_build   lean_run_code , , * , "}
    )
    assert "lean_goal" in tools and "lean_build" not in tools and "lean_run_code" not in tools
    for rt in remote_tools:
        assert rt not in tools

    # 3. CLI --disable-tools and prefix form cannot bypass default remote exclusions.
    for cli_args in (
        ["--disable-tools", "lean_build"],
        ["--disable-tools=lean_build"],
        ["--dis=lean_build"],
    ):
        tools, _ = lsp_list_tools(extra_args=cli_args)
        assert "lean_goal" in tools and "lean_build" not in tools
        for rt in remote_tools:
            assert rt not in tools, f"remote tool {rt} leaked under args={cli_args}"

    # 4. Invalid opt-in fails closed and warns on stderr.
    for env_key in ("HOMEBREW_LEAN_LSP_MCP_REMOTE_SEARCH", "LEAN_LSP_MCP_REMOTE_SEARCH"):
        tools, stderr = lsp_list_tools(extra_env={env_key: "maybe"})
        assert "failing closed" in stderr, f"expected fail-closed warning for {env_key}: {stderr}"
        for rt in remote_tools:
            assert rt not in tools

    # 5. Explicit opt-in enables all 4 remote tools and stops forcing LEAN_LOOGLE_LOCAL_ONLY.
    for env_key in ("HOMEBREW_LEAN_LSP_MCP_REMOTE_SEARCH", "LEAN_LSP_MCP_REMOTE_SEARCH"):
        tools, _ = lsp_list_tools(extra_env={env_key: "1"})
        for rt in remote_tools:
            assert rt in tools, f"remote tool {rt} missing with {env_key}=1"

    r = run_cmd(
        [lean_lsp_bin],
        extra_env={"LEAN_LSP_MCP_REMOTE_SEARCH": "1", "LEAN_LOOGLE_LOCAL_ONLY": "bogus"},
        stdin_data="",
    )
    assert r.returncode != 0 and "LEAN_LOOGLE_LOCAL_ONLY" in r.stderr, (
        f"expected LEAN_LOOGLE_LOCAL_ONLY validation failure when opted in: rc={r.returncode} err={r.stderr}"
    )

    # 6. Non-loopback --host (including prefix --ho) rejected with exit 2.
    for bad_args in (
        ["--host", "0.0.0.0"],
        ["--host=0.0.0.0"],
        ["--host", "::"],
        ["--ho", "0.0.0.0"],
        ["--ho=0.0.0.0"],
    ):
        r = run_cmd([lean_lsp_bin, *bad_args])
        assert r.returncode == 2 and "non-loopback --host" in r.stderr, (
            f"expected exit 2 non-loopback rejection for {bad_args}: rc={r.returncode} err={r.stderr}"
        )

    for host in ("127.0.0.1", "localhost", "::1", "[::1]"):
        for good_args in (["--host", host, "--version"], [f"--host={host}", "--version"]):
            r = run_cmd([lean_lsp_bin, *good_args])
            assert r.returncode == 0 and "0.33.0" in r.stdout, f"loopback rejected for {good_args}: {r.stderr}"

    for env_key in ("HOMEBREW_LEAN_LSP_MCP_ALLOW_NON_LOOPBACK", "LEAN_LSP_MCP_ALLOW_NON_LOOPBACK"):
        r = run_cmd([lean_lsp_bin, "--host", "0.0.0.0", "--version"], extra_env={env_key: "1"})
        assert r.returncode == 0 and "0.33.0" in r.stdout

    # 7. Flag scanning stops at `--`.
    r = run_cmd([lean_lsp_bin, "--", "--host", "0.0.0.0"])
    assert r.returncode == 2
    assert "non-loopback --host" not in r.stderr
    assert "unrecognized arguments" in r.stderr

    # =========================================================================
    # Part 2: lean-probe hardening, fail-closed missing REPL & MCP stdio tests
    # =========================================================================
    r = run_cmd([lean_probe_bin, "--version"])
    assert r.returncode == 0 and r.stdout.strip() == "lean-probe 0.4.0", f"bad version: {r.stdout} {r.stderr}"

    r = run_cmd([lean_probe_bin])
    assert r.returncode == 2 and "usage: lean-probe" in r.stderr

    for subcmd in ("update", "self-update", "upgrade"):
        r = run_cmd([lean_probe_bin, subcmd])
        assert r.returncode == 2 and "self-updates are disabled" in r.stderr, (
            f"self-update subcommand {subcmd} not blocked: rc={r.returncode} err={r.stderr}"
        )

    for bad_args in (
        ["mcp", "--host", "0.0.0.0"],
        ["mcp", "--host=0.0.0.0"],
        ["mcp", "--host"],
    ):
        r = run_cmd([lean_probe_bin, *bad_args])
        assert r.returncode == 2 and "--host" in r.stderr, (
            f"bad host not blocked for {bad_args}: rc={r.returncode} err={r.stderr}"
        )

    # Option value skipping & `--` stop-scan.
    not_a_proj = tmpdir / "not-a-project"
    not_a_proj.mkdir()
    r = run_cmd([lean_probe_bin, "check", "--cwd", str(not_a_proj), "--code", "--host 0.0.0.0"])
    assert r.returncode == 1
    assert json.loads(r.stdout)["error_code"] == "no_project_root"

    r = run_cmd([lean_probe_bin, "check", "--", "--host", "0.0.0.0"])
    assert r.returncode == 2
    assert "non-loopback --host" not in r.stderr

    # Missing-REPL fail-closed behavior inside a valid Lake project.
    no_repl_proj = tmpdir / "no-repl-project"
    no_repl_proj.mkdir()
    (no_repl_proj / "lakefile.toml").write_text('name = "demo"\n', encoding="utf-8")
    (no_repl_proj / "lean-toolchain").write_text("leanprover/lean4:v4.35.0\n", encoding="utf-8")

    r = run_cmd([lean_probe_bin, "status", "--cwd", str(no_repl_proj)])
    assert r.returncode == 0
    status_payload = json.loads(r.stdout)
    assert status_payload["available"] is True
    assert status_payload["repl_dir"] == ""
    assert status_payload["warmed"] is False

    r = run_cmd([lean_probe_bin, "check", "--cwd", str(no_repl_proj), "--code", "example : True := trivial"])
    assert r.returncode == 1
    missing_repl = json.loads(r.stdout)
    assert missing_repl["success"] is False
    assert missing_repl["error_code"] == "lean_interact_start_failed"
    assert "automatic REPL download is disabled" in missing_repl["error"]

    # Pre-staged local REPL + stub lake end-to-end CLI and stdio MCP handshake.
    staged_proj = tmpdir / "staged-project"
    repl_dir = staged_proj / ".lake" / "packages" / "repl"
    repl_bin_dir = repl_dir / ".lake" / "build" / "bin"
    repl_bin_dir.mkdir(parents=True)
    (staged_proj / "lakefile.toml").write_text('name = "staged"\n', encoding="utf-8")
    (staged_proj / "lean-toolchain").write_text("leanprover/lean4:v4.35.0\n", encoding="utf-8")
    (repl_dir / "lean-toolchain").write_text("leanprover/lean4:v4.35.0\n", encoding="utf-8")

    repl_bin = repl_bin_dir / "repl"
    repl_bin.write_text(
        f"#!{shutil.which('bash')}\n"
        f"exec {sys.executable} -u -c '\n"
        "import json, sys\n"
        "buf = []\n"
        "for line in sys.stdin:\n"
        '    if line.strip() == "":\n'
        "        if buf:\n"
        '            json.loads("\\n".join(buf))\n'
        "            buf.clear()\n"
        '            sys.stdout.write(json.dumps({"env": 0, "messages": []}) + "\\n\\n")\n'
        "            sys.stdout.flush()\n"
        "    else:\n"
        "        buf.append(line)\n"
        "'\n",
        encoding="utf-8",
    )
    repl_bin.chmod(0o755)

    stub_lake = tmpdir / "stub-lake"
    stub_lake.write_text(
        f"#!{shutil.which('bash')}\n"
        "set -euo pipefail\n"
        'if [[ "''${1:-}" = "env" ]]; then\n'
        "  shift\n"
        '  exec "$@"\n'
        "fi\n"
        "exit 0\n",
        encoding="utf-8",
    )
    stub_lake.chmod(0o755)

    r = run_cmd([
        lean_probe_bin,
        "check",
        "--cwd",
        str(staged_proj),
        "--lake-path",
        str(stub_lake),
        "--code",
        "theorem demo : True := trivial",
    ])
    assert r.returncode == 0, f"staged check failed: {r.stdout} {r.stderr}"
    staged_check = json.loads(r.stdout)
    assert staged_check["success"] is True and staged_check["ok"] is True

    # Stdio MCP initialize + tools/list + tools/call roundtrip.
    mcp_env = base_env.copy()
    mcp_env["LEAN_PROBE_LAKE_PATH"] = str(stub_lake)
    proc = subprocess.Popen(
        [lean_probe_bin, "mcp"],
        stdin=subprocess.PIPE,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        text=True,
        env=mcp_env,
    )
    try:
        assert proc.stdin and proc.stdout and proc.stderr

        def send_and_recv(msg):
            proc.stdin.write(json.dumps(msg) + "\n")
            proc.stdin.flush()
            line = proc.stdout.readline()
            assert line, f"lean-probe mcp closed stdout; stderr={proc.stderr.read()}"
            return json.loads(line)

        resp1 = send_and_recv({
            "jsonrpc": "2.0",
            "id": 1,
            "method": "initialize",
            "params": {
                "protocolVersion": "2025-06-18",
                "capabilities": {},
                "clientInfo": {"name": "formal-nix-check", "version": "1"},
            },
        })
        assert resp1["result"]["serverInfo"]["name"] == "lean-probe"
        assert resp1["result"]["serverInfo"]["version"] == "0.4.0"

        proc.stdin.write(json.dumps({"jsonrpc": "2.0", "method": "notifications/initialized"}) + "\n")
        proc.stdin.flush()

        resp2 = send_and_recv({"jsonrpc": "2.0", "id": 2, "method": "tools/list"})
        tool_names = [t["name"] for t in resp2["result"]["tools"]]
        assert tool_names == [
            "lean_check",
            "lean_check_target",
            "lean_status",
            "lean_proof_state",
            "lean_tactic",
            "lean_close_proof",
        ], f"unexpected lean-probe tools: {tool_names}"

        resp3 = send_and_recv({
            "jsonrpc": "2.0",
            "id": 3,
            "method": "tools/call",
            "params": {
                "name": "lean_check",
                "arguments": {"cwd": str(staged_proj), "code": "theorem t : True := trivial"},
            },
        })
        check_payload = json.loads(resp3["result"]["content"][0]["text"])
        assert check_payload["success"] is True and check_payload["ok"] is True

        proc.stdin.close()
        stderr = proc.stderr.read()
        rc = proc.wait(timeout=15)
        assert rc == 0, f"lean-probe mcp exited {rc}; stderr={stderr}"
    finally:
        if proc.poll() is None:
            proc.kill()
            proc.wait(timeout=5)

    # Verify passive skill staging and zero HOME mutations (side-effect-free LeanInteract import).
    assert (lean_probe_root / "share" / "lean-probe" / "skills" / "lean-probe" / "SKILL.md").is_file()
    home_entries = list(Path(os.environ["HOME"]).iterdir())
    assert home_entries == [], f"unexpected HOME mutations: {home_entries}"

    print("ALL_LEAN_MCP_CHECKS_PASSED")
    PY

    mkdir -p "$out"
    cat > "$out/report.txt" <<'EOF'
    lean-lsp-mcp=0.33.0
    lean-probe=0.4.0
    status=passed
    EOF
  ''
