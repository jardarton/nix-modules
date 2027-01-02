# Drives the MCP server as two agent sessions would, on a machine without a GPU.
{ homeManagerModule, agentScreensModule }:
{ pkgs, ... }:
let
  # A minimal MCP client. It runs the calls from argv, saves screenshots, prints
  # the text replies, and with "hold" stays connected until its stdin closes.
  client = pkgs.writers.writePython3Bin "mcp-client" { flakeIgnore = [ "E501" ]; } ''
    import base64
    import json
    import subprocess
    import sys

    server = subprocess.Popen(["agent-screens-mcp"], stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True)


    def request(rid, method, params):
        server.stdin.write(json.dumps({"jsonrpc": "2.0", "id": rid, "method": method, "params": params}) + "\n")
        server.stdin.flush()
        reply = json.loads(server.stdout.readline())
        assert reply["id"] == rid and "result" in reply, reply
        return reply["result"]


    request(0, "initialize", {})
    tools = {tool["name"] for tool in request(1, "tools/list", {})["tools"]}
    for rid, arg in enumerate(sys.argv[1:], 2):
        if arg == "hold":
            print("holding", flush=True)
            sys.stdin.read()
            continue
        name, _, arguments = arg.partition("=")
        assert name in tools, name
        result = request(rid, "tools/call", {"name": name, "arguments": json.loads(arguments or "{}")})
        for item in result["content"]:
            if item["type"] == "image":
                with open("/tmp/screenshot.png", "wb") as f:
                    f.write(base64.b64decode(item["data"]))
            else:
                print(item["text"], flush=True)
        assert not result.get("isError"), name
  '';
in
{
  name = "agent-screens";

  nodes.machine = {
    imports = [ homeManagerModule ];

    virtualisation = {
      memorySize = 3072;
      cores = 4;
    };

    programs.zsh.enable = true;
    users.users.alice = {
      isNormalUser = true;
      uid = 1000;
      linger = true;
      shell = pkgs.zsh;
    };
    environment.systemPackages = [
      client
      pkgs.imagemagick
      pkgs.xdpyinfo
    ];

    home-manager.useGlobalPkgs = true;
    home-manager.users.alice = {
      imports = [ agentScreensModule ];
      home.stateVersion = "26.05";
      programs.zsh.enable = true;
      modules.home.agent-screens.memoryMax = "2G";
      # As on a host with a real Wayland desktop.
      systemd.user.sessionVariables.WAYLAND_DISPLAY = "wayland-0";
    };
  };

  testScript = ''
    import shlex

    def alice(command, env=""):
        return f"su - alice -c {shlex.quote(f'export XDG_RUNTIME_DIR=/run/user/1000 {env}; {command}')}"

    def session(key, *calls):
        return alice("mcp-client " + " ".join(map(shlex.quote, calls)), f"CLAUDE_CODE_SESSION_ID={key}")

    SHELL = "/home/alice/.claude/skills/agent-screens"

    machine.wait_for_unit("multi-user.target")
    machine.wait_for_unit("home-manager-alice.service")
    machine.wait_until_succeeds("test -S /tmp/agent-screens-1000/ctl.sock")

    with subtest("the password and the socket are private"):
        machine.succeed("test $(stat -c %a /tmp/agent-screens-1000) = 700")
        for name in ("vnc-password", "vncpasswd"):
            machine.succeed(f"test $(stat -c %a /home/alice/.config/agent-screens/{name}) = 600")
        machine.succeed("test $(wc -c < /home/alice/.config/agent-screens/vnc-password) = 8")

    with subtest("two sessions get their own screens"):
        for key in ("first", "second"):
            machine.succeed(f"mkfifo /tmp/{key} && chmod 666 /tmp/{key}")
            machine.succeed(f"(sleep infinity > /tmp/{key} & echo $! > /tmp/{key}.pid) >&2")
            machine.succeed(f"({session(key, 'screen_info', 'hold')} < /tmp/{key} > /tmp/{key}.out 2>&1 &) >&2")
            machine.wait_until_succeeds(f"grep holding /tmp/{key}.out", timeout=60)
        listing = machine.succeed(alice("agent-screens list"))
        print(listing)
        assert ":101" in listing and ":102" in listing, listing

    with subtest("VNC listens only on localhost"):
        machine.succeed("ss -tln | grep 127.0.0.1:5911")
        machine.fail("ss -tln | grep -E '(0.0.0.0|\\*):5911'")

    with subtest("memory limits apply"):
        show = "systemctl --user show -P MemoryMax "
        assert machine.succeed(alice(show + "agent-screens-1.slice")).strip() == str(2 * 1024**3)
        assert machine.succeed(alice(show + "agent-screens.slice")).strip() != "infinity"
        machine.succeed(alice("systemctl --user show -P ControlGroup agent-screens-1.slice | grep agent-screens.slice/"))

    with subtest("shell commands use the screen of their session"):
        machine.succeed(f"grep -q agent-screens-mcp {SHELL}/.mcp.json")
        hook = machine.succeed(f"${pkgs.jq}/bin/jq -r '.hooks.SessionStart[0].hooks[0].command' {SHELL}/hooks/hooks.json").strip()
        machine.succeed(alice(f"CLAUDE_ENV_FILE=/tmp/env {hook}"))
        for shell in ("bash", "zsh"):
            for key, display in (("first", ":101"), ("second", ":102")):
                out = machine.succeed(alice(
                    f"{shell} -c '. /tmp/env; echo \"$DISPLAY [$WAYLAND_DISPLAY]\"'",
                    f"CLAUDE_CODE_SESSION_ID={key} DISPLAY=:0 WAYLAND_DISPLAY=wayland-0")).strip()
                assert out == f"{display} []", (shell, out)
        # Codex has no hook file. Its commands run in zsh, which reads .zshenv.
        out = machine.succeed(alice("zsh -c 'echo $DISPLAY'", "AGENT_SCREENS_AGENT=codex CODEX_THREAD_ID=second")).strip()
        assert out == ":102", out
        out = machine.succeed(alice("zsh -c 'echo \"[$DISPLAY]\"'", "DISPLAY= CODEX_THREAD_ID=second")).strip()
        assert out == "[]", out

    def release(key):
        machine.succeed(f"kill $(cat /tmp/{key}.pid)")

    with subtest("a session that comes back keeps its screen, and can type and click"):
        release("first")
        machine.wait_until_succeeds("ls /tmp/agent-screens-1000/by-key | grep -x first.1")
        out = machine.succeed(session(
            "first", "screen_info",
            'launch={"command": "xterm -e \'read line; echo \\"$line\\" > /tmp/typed; env > /tmp/app-env; sleep 1000\'"}',
            'wait={"seconds": 4}', "windows",
            'click={"x": 300, "y": 300}', 'type_text={"text": "hello é я\\n"}',
            'wait={"seconds": 1}', "screenshot"))
        print(out)
        assert "DISPLAY=:101" in out, out
        typed = machine.wait_until_succeeds("cat /tmp/typed", timeout=20).strip()
        assert typed == "hello é я", typed
        machine.succeed("grep -x WAYLAND_DISPLAY= /tmp/app-env")
        machine.succeed("magick identify -format %wx%h /tmp/screenshot.png | grep -x 1440x900")
        machine.copy_from_machine("/tmp/screenshot.png", "terminal")

    with subtest("the browser opens on the screen with its own profile"):
        machine.succeed("echo '<title>Agent page</title><h1>Hello from a private screen</h1>' > /tmp/page.html")
        machine.succeed(session("first", 'open_url={"url": "file:///tmp/page.html"}'))
        machine.wait_until_succeeds(session("first", "windows") + " | grep 'Agent page'", timeout=90)
        machine.succeed(session("first", 'wait={"seconds": 3}', "screenshot"))
        machine.succeed("pgrep -af -- --user-data-dir=/home/alice/.cache/agent-screens/screens/1/chrome")
        machine.copy_from_machine("/tmp/screenshot.png", "browser")

    with subtest("a daemon restart closes the screens and leaves nothing behind"):
        machine.succeed(alice("systemctl --user restart agent-screens"))
        machine.wait_until_succeeds(alice("agent-screens list"))
        assert machine.succeed(alice("agent-screens list")).strip() == ""
        machine.wait_until_fails("pgrep Xvnc")
        machine.fail("pgrep -f user-data-dir=/home/alice/.cache/agent-screens")
  '';
}
