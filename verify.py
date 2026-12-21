#!/usr/bin/env python3
"""two-hand: the press runs only while both buttons are held and were pressed within 0.5 s of each other, judged by the press controller; a button held down in advance does not count, and letting go of either stops it."""
import os
import re
import sys
import time

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "tools"))
from appplayer import AppPlayer  # noqa: E402
from mcpclient import Server  # noqa: E402

HERE = os.path.dirname(os.path.abspath(__file__))
SERVER = os.path.join(HERE, "twohand_server")
CAP = os.path.join(HERE, "captures")
SERVER_ID = "com.makemind.sample.two_hand"


def until(s, test, tries=40):
    for _ in range(tries):
        st = s.call("press.state")
        if test(st):
            return st
        time.sleep(0.1)
    raise AssertionError(st)


def hands(s, *actions):
    return s.call("press.hands", {"actions": list(actions)})


def last(st):
    return st["log"][-1]["line"] if st["log"] else ""


# The rule, over MCP.
with Server(["dart", "run", "bin/server.dart"], cwd=SERVER) as s:
    until(s, lambda st: st["press"] == "press STOPPED")
    hands(s, "left down")                                                # left taped down
    time.sleep(1.5)
    hands(s, "right down")
    st = until(s, lambda st: last(st).startswith("controller: refused: right came"))
    assert re.fullmatch(r"controller: refused: right came 1\.[5-9] s after left · release both, press together", last(st)), st
    hands(s, "right up", "right down")                                   # left still taped: still refused
    st = until(s, lambda st: last(st) == "controller: refused: release both buttons before the next stroke")
    assert st["press"] == "press STOPPED", st
    hands(s, "left up", "right up")
    hands(s, "left down", "right down")
    st = until(s, lambda st: st["press"] == "press RUNNING")
    assert re.fullmatch(r"controller: running · both pressed within \d+ ms", last(st)), st
    hands(s, "right up")
    st = until(s, lambda st: st["press"] == "press STOPPED")
    assert last(st) == "controller: stopped · right released", st
    assert hands(s, "foot down")["notice"] == 'refused: unknown action "foot down"'

# The same on the screen, which is told at every report.
ap = AppPlayer()
ap.register_server(SERVER_ID, "Two Hand", server_dir=SERVER)
ap.restart()
ap.open_server(SERVER_ID)
ap.wait_text("KESTREL METALWORKS · PRESS 1 · TWO-HAND CONTROL")
ap.wait_exact("press STOPPED", timeout=20)
ap.tap("Stand-in: left held down")
time.sleep(1.5)
ap.tap("Stand-in: right pressed")
ap.wait_text("release both, press together", timeout=10)
ap.expect_text("press STOPPED")
ap.shot(f"{CAP}/01_left_held_in_advance_refused.png")
ap.tap("Stand-in: both released")
ap.wait_text("left up · right up", timeout=10)
ap.tap("Stand-in: both pressed together")
ap.wait_exact("press RUNNING", timeout=10)
ap.shot(f"{CAP}/02_both_together_runs.png")
ap.tap("Stand-in: right released")
ap.wait_text("controller: stopped · right released", timeout=10)
print("two-hand: a left button held more than 0.5 s ahead was refused by the controller; both together ran the press and letting go of right stopped it")
