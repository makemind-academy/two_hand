# two-hand

Two buttons keep both hands away from the tool only if both are pressed for each stroke; one button taped down turns it back into a one-hand press. So the press controller runs the press only while both buttons are held and the second went down within 0.5 s of the first. Letting go of either stops it, and the next stroke needs both released first. The timing and the refusals come from the controller, not from the server or the screen. The screen subscribes to `shop://press-1` once and is told at every report.

There is no hardware here: `press/press.c` is a C stand-in for the press controller. The buttons on the screen stand in for the operator's hands and are labelled as such. The screen says so.

| Hands | Controller |
|---|---|
| left held down, right pressed 1.5 s later | refused: right came 1.5 s after left · release both, press together |
| right released and pressed again, left still held | refused: release both buttons before the next stroke |
| both released, then pressed together | running · both pressed within N ms |
| right released | stopped · right released |

## What is here

- `press/` — the C stand-in.
- `twohand_server/` — Dart MCP server (`mcp_server` from pub.dev) that passes button presses to the controller, shows the controller's decisions and the buttons' state, publishes them as a resource and notifies subscribers, and serves the app's page as a `ui://` resource.
- `two_hand.mbd/` — the app as a folder of JSON. No build step.
- `captures/` — screenshots taken from AppPlayer by `verify.py`.
- `verify.py`, `verify.sh` — the check.

## Open it in AppPlayer

Build the controller (`cc -O2 -o press press.c` in `press/`), then add a server app with command `dart`, arguments `run <absolute path>/twohand_server/bin/server.dart`. The server finds its own files from where it is, so no working folder is needed.

## Verify

```bash
bash verify.sh
```

Over MCP first, the whole table, then on the screen for the held left button, both together, and letting go of right.
