#!/usr/bin/env python3
"""Check which samples usage-pace-record.sh marks as fresh."""

import json
import os
import subprocess
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
RECORD = os.path.join(HERE, "usage-pace-record.sh")


def record(home, weekly, five_hour):
    limits = {"seven_day": {"used_percentage": weekly, "resets_at": 2000000000}}
    if five_hour is not None:
        limits["five_hour"] = {"used_percentage": five_hour, "resets_at": 1900000000}
    payload = {"session_id": "a", "model": {"id": "claude-test"}, "rate_limits": limits}
    env = {**os.environ, "HOME": home, "CLAUDE_CONFIG_DIR": home}
    subprocess.run(["bash", RECORD], input=json.dumps(payload), text=True, env=env, check=True)
    with open(os.path.join(home, "usage-pace.jsonl")) as fh:
        return json.loads(fh.readlines()[-1])["fresh"]


with tempfile.TemporaryDirectory() as home:
    assert record(home, 1, 8) is False, "a first look says nothing about its age"
    assert record(home, 1, 9) is True, "a new 5-hour figure comes from a reply"
    assert record(home, 1, None) is False, "the 5-hour window ran out, no reply came"
    assert record(home, 1, 0) is True, "a new 5-hour window comes from a reply"
    assert record(home, 2, None) is True, "a new weekly figure comes from a reply"
print("ok")
