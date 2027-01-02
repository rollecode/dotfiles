# Self-check for which ended sessions tmux-layout-save keeps.
import importlib.machinery, importlib.util, os
path = os.path.join(os.path.dirname(os.path.abspath(__file__)), "tmux-layout-save")
loader = importlib.machinery.SourceFileLoader("save", path)
spec = importlib.util.spec_from_loader("save", loader)
s = importlib.util.module_from_spec(spec); loader.exec_module(s)

prev = {"windows": [{"session": "a", "server": "b1:10", "position": [1, 2]}],
        "detached": [{"session": "ended", "server": "b1:10"}, {"session": "old"},
                     {"session": "live", "server": "b1:10"}]}
names = lambda entries: sorted(e["session"] for e in entries)

assert names(s.carried_over(prev, {"live"}, "b1:10")) == ["old"]
assert names(s.carried_over(prev, {"live"}, "b2:20")) == ["a", "ended", "old"]
assert names(s.carried_over(prev, set(), None)) == ["a", "ended", "live", "old"]

hc_prev = {"hc": [{"name": "x", "core": "b1:5"}, {"name": "y", "core": "b0:4"}, {"name": "z"}]}
assert [t["name"] for t in s.hc_carried_over(hc_prev, {"z"}, "b1:5")] == ["y"]
print("ok")
