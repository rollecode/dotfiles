# Self-check for which claude tabs claude-idle-close closes.
import importlib.machinery, importlib.util, os
path = os.path.join(os.path.dirname(os.path.abspath(__file__)), "claude-idle-close")
loader = importlib.machinery.SourceFileLoader("idle", path)
spec = importlib.util.spec_from_loader("idle", loader)
c = importlib.util.module_from_spec(spec); loader.exec_module(c)

H, NOW = 3600, 1_000_000
EMPTY = "\x1b[39m❯\xa0"
def v(status="idle", used=NOW - 25 * H, started=0, screen=EMPTY, jobs=()):
    return c.verdict(status, used, started, screen, jobs, NOW)

assert v() == "close"
assert v(screen="❯\xa0\x1b[2mrun the tests\x1b[0m") == "close"
assert v(screen="❯\xa0half a thought") != "close"
assert v(screen="  text\n❯ 1. Yes\n  2. No") != "close"
assert v(screen="") != "close"
assert v(used=NOW - 23 * H) != "close"
assert v(status="busy") != "close"
assert v(used=None) != "close"
assert v(jobs=["bash"]) != "close"
assert v(status=None, used=None, screen="Trust this folder?\n❯ No, exit") == "close"
assert v(status=None, used=None, screen="Trust this folder?", started=NOW - H) != "close"
assert v(status=None, used=None) != "close"
print("ok")
