# Self-check for the command tmux-layout-restore types into a session.
import importlib.machinery, importlib.util, os, tempfile
path = os.path.join(os.path.dirname(os.path.abspath(__file__)), "tmux-layout-restore")
loader = importlib.machinery.SourceFileLoader("restore", path)
spec = importlib.util.spec_from_loader("restore", loader)
r = importlib.util.module_from_spec(spec); loader.exec_module(r)
r.CLAUDE_IDS = tempfile.mkdtemp()
open(os.path.join(r.CLAUDE_IDS, "lobby"), "w").write("abc-123\n")

def lc(session, cmd, argv): return r.launch_command(session, {"cmd": cmd, "argv": argv}, True)

assert lc("lobby", "claude", ["claude", "--resume"]) == "claude --resume abc-123"
assert lc("lobby", "claude", ["claude", "--resume", "irc-client"]) == "claude --resume abc-123"
assert lc("lobby", "claude", ["/x/claude", "--remote-control", "lobby", "-c"]) == "/x/claude --remote-control lobby --resume abc-123"
assert lc("lobby", "claude", ["claude", "-r", "--model", "opus"]) == "claude --model opus --resume abc-123"
assert lc("lobby", "claude", []) == "claude --resume abc-123"
assert lc("nobody", "claude", ["claude", "--resume", "x"]) == "claude --resume x"
assert lc("nobody", "claude", ["claude", "--resume"]) is None
assert lc("srv", "ssh", ["ssh", "-p", "2222", "example.com"]) == "ssh -p 2222 example.com"
assert lc("m", "sudo", ["sudo", "su", "mastodon"]) is None
assert lc("m", "bash", []) is None

def plan(cmd, argv, **tab): return r.tab_plan("nobody", dict(tab, cmd=cmd, argv=argv), False)

assert plan("claude", ["claude", "--resume", "x"]) == ("claude --resume x", True)
assert plan("claude", ["sudo", "su", "mastodon"]) == ("sudo su mastodon", False)
assert plan("claude", ["claude"], config_dir="/c") == ("CLAUDE_CONFIG_DIR=/c claude", False)
assert plan("npm", ["npm", "run", "dev"]) == ("npm run dev", False)
assert plan("bash", ["-bash"]) == ("", False)
assert plan("claude", ["claude"], parked="claude --resume y") == ("claude --resume y", False)

sudo = ("sudo su mastodon -c 'cd /opt/mastodon && bash -ic '\"'\"'claude --resume x'\"'\"'; exec bash'", True)
assert plan("claude", ["claude", "--resume"], resume="x", run_as="mastodon", run_cwd="/opt/mastodon") == sudo
assert plan("claude", ["claude", "--resume"], run_as="mastodon", run_cwd="/opt/mastodon")[1] is False
print("ok")
