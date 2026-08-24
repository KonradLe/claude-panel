# Claude Panel

A desk-side usage monitor for [Claude Code](https://claude.com/claude-code):
your rate limits, active sessions and token burn — on a cheap 3.5" USB screen
next to your keyboard, and in the browser.

A tiny pixel mascot lives in the header: it sleeps when nothing is running,
walks (then runs, kicking up dust) as your token burn rate rises, sweats when
a limit passes 85%, and flashes a blue "!" bubble when a session is waiting
for your decision.

> UI is switchable **English/Polish** — a PL/EN toggle in the browser
> dashboard, `--lang en` for the screen. Docs in Polish:
> [docs/README.pl.md](docs/README.pl.md) (includes the full list of hardware
> gotchas we hit while building this).

<p align="center"><img src="docs/screenshot.png" width="320" alt="Claude Panel on the 3.5-inch screen (demo data)"></p>

## What it shows

- **Official rate limits** — the 5-hour window, the weekly limit and the
  per-model weekly limit (if your plan has one), in percent with reset
  countdowns. These come from the same endpoint the Claude Code client uses —
  no estimating. Limits are **per account, not per machine**: usage from every
  computer and remote server you are logged in on lands in the same numbers.
  When the reading goes stale the panel says so instead of showing it as
  current (see below).
- **Active sessions by name** — your custom session titles (or AI-generated
  ones), with a blinking status dot: green = working, steady dim = finished,
  blue = **waiting for your input** (requires hooks, see below).
- **Token counters** — output tokens in the current 5-hour window, and a
  **7-day split by model** (stacked share bar + legend: Opus / Sonnet / Fable
  …), computed locally from your transcripts. These stay accurate even when
  the limits reading goes stale, because they never touch the API.

Everything runs locally. Your OAuth token is read from your own
`~/.claude/.credentials.json` at request time, is never stored or logged, and
is only ever sent to `api.anthropic.com` — the panel plugs into *your* Claude
automatically because it reads *your* machine's Claude Code data.

The server listens on loopback only and refuses requests carrying a foreign
`Host` header (that is what stops a web page from reaching it via DNS
rebinding) or a cross-site `Origin`/`Sec-Fetch-Site`, so a page you happen to
have open cannot read your session titles or post fake hook alerts.

## Hardware

Any **Turing Smart Screen 3.5"** or "USBMonitor" clone (USB ID `1A86:5722`,
sold on AliExpress/Temu as "3.5 inch USB screen AIDA64", ~$10–15). It shows up
as a serial port, not a display — this project speaks its protocol directly
(rev A, 320×480 portrait), based on
[turing-smart-screen-python](https://github.com/mathoudebine/turing-smart-screen-python).

👉 **The exact screen I use is this one on Temu: https://temu.to/k/ezbo6d0qn7j**
*(affiliate link — same price for you, small kickback for me. Any `1A86:5722`
clone works just as well.)*

**No screen? The browser dashboard works on its own** — just run the server
and open `http://127.0.0.1:4747`.

## Requirements

- Windows 10/11, or Linux (developed and tested on Ubuntu)
- [Claude Code](https://claude.com/claude-code) installed and logged in
  (subscription/OAuth login; the limits gauges need `~/.claude/.credentials.json`)
- Node.js 18+
- Python 3.10+ with `Pillow` and `pyserial`:
  `pip install Pillow pyserial`
- Linux only: membership in the `dialout` group, so the USB screen's serial
  port is readable (`sudo usermod -aG dialout $USER`, then log out and back in)

## Install

**Windows**

```bat
git clone https://github.com/KonradLe/claude-panel.git
cd claude-panel
install.bat
```

`install.bat` checks Node/Python, installs the two Python packages, offers to
add the panel to Windows autostart and starts it. That's the whole setup.

**Linux**

```bash
git clone https://github.com/KonradLe/claude-panel.git
cd claude-panel
./install.sh
```

`install.sh` does the same: checks Node/Python, installs `Pillow` and
`pyserial` (falling back to `python3-pil` / `python3-serial` when pip refuses
under PEP 668), checks your access to the screen's serial port, and offers to
install two **systemd user services** — `claude-panel-server` and
`claude-panel-screen` — that start with your session and restart on failure.

**The USB screen can be plugged in at any time** — before or after install.
It's auto-detected by its hardware signature and reconnects by itself after
being unplugged (the loop retries in the background). The browser dashboard
works without the screen at all.

## Manual start

```bash
# 1. data server + browser dashboard
node server.js
# -> http://127.0.0.1:4747

# 2. (optional) the USB screen, auto-detected by hardware signature
python3 render.py --serial AUTO      # python render.py on Windows
```

`python3 turing.py --list` prints every serial port and marks the one that
looks like the screen — the first thing to run when it is not picked up.

### Autostart (Windows)

`install.bat` sets this up for you. By hand: create a shortcut to
`panel-start.vbs` in `shell:startup`. It launches both supervisor scripts
(`run-server.bat`, `run-screen.bat`) hidden; each restarts its process 5 s
after a crash.

### Autostart (Linux)

`install.sh` sets this up for you. By hand:

```bash
systemctl --user enable --now claude-panel-server claude-panel-screen
systemctl --user stop claude-panel-screen        # clean stop, see below
journalctl --user -u claude-panel-screen -f      # logs
sudo loginctl enable-linger $USER                # keep running without a login session
```

Without systemd, `./panel-start.sh` launches `run-server.sh` and
`run-screen.sh` in the background; each restarts its process 5 s after a crash
and logs to `logs/`.

### Stopping the screen loop cleanly

Never *hard*-kill the python process mid-transmission: `kill -9` in the middle
of a bitmap desyncs the screen's command parser (the loop resyncs on the next
connect, but the screen shows garbage until then). Two clean ways:

- create a `stop.flag` file in the project folder, or
- send `SIGTERM` — plain `kill`, `systemctl --user stop`, Ctrl+C. The loop
  finishes the frame it is on and exits between writes. A second signal
  terminates immediately.

## Configuration

| Env var | Default | Meaning |
|---|---|---|
| `PANEL_PORT` | `4747` | HTTP port |
| `PANEL_BIND` | `127.0.0.1` | set `0.0.0.0` to allow LAN access (e.g. a wall tablet) — note the API exposes session titles, project paths and your account name, and `/api/hook` accepts unauthenticated POSTs from anything that can reach the port |
| `PANEL_USAGE_POLL_MS` | `180000` | how often to poll the usage API (429-backoff built in, honours `Retry-After`) |
| `PANEL_NO_API` | – | set `1` to skip the API and rely on Claude Code's cached limits only |

`render.py` flags: `--serial AUTO|COMx|/dev/ttyACMx`, `--interval` (data refresh, s),
`--tick` (mascot animation step, s), `--brightness 0-100`,
`--lang pl|en` (screen language, also via `PANEL_LANG`).

The browser dashboard has its own PL/EN toggle in the header (persisted in
localStorage).

### When the numbers look stale

The usage endpoint is shared by every Claude Code client on your account, so a
busy account can get `429 Too Many Requests` — and then the panel has nothing
fresh to show. Rather than presenting an old percentage as if it were current,
it marks it:

- an amber **DATA IS n min OLD** bar above the limits,
- the whole limits block dimmed, on the screen and in the browser,
- the age in the header, in amber.

The token counters at the bottom stay bright either way — those are computed
locally from your transcripts and are always current.

The panel polls every 3 minutes, honours `Retry-After`, and caps its 429
backoff at 10 minutes. If you keep seeing the stale bar, raise
`PANEL_USAGE_POLL_MS` (fewer requests means fewer rejections) — the reading
will be a little older, but it will keep arriving.

## "Waiting for you" alerts (optional)

The blue state needs Claude Code hooks. Add to `~/.claude/settings.json`
(one entry per event: `Notification`, `Stop`, `UserPromptSubmit`):

```json
"hooks": {
  "Notification": [
    { "hooks": [ { "type": "command", "command": "curl -s -m 2 -X POST -H \"Content-Type: application/json\" --data-binary @- http://127.0.0.1:4747/api/hook" } ] }
  ]
}
```

On Windows use `curl.exe` instead of `curl` (plain `curl` there is a
PowerShell alias for `Invoke-WebRequest`, which takes different flags).

`-m 2` matters: if the panel is down, curl gives up after 2 s instead of
blocking Claude Code.

## How it works

- `server.js` — no-dependency Node server. Incrementally tails
  `~/.claude/projects/**/*.jsonl` for per-message token usage and session
  titles, polls the usage endpoint (with exponential backoff on 429 and an
  on-disk cache so values never travel backwards), serves `/api/state`.
- `render.py` — draws a 320×480 frame with Pillow and sends **only changed
  rectangles** over serial (a typical update is ~200 bytes vs 307 KB for a
  full frame). The mascot and blinking dots are tiny partial updates between
  data refreshes.
- `turing.py` — minimal rev-A protocol driver: 64 KB write chunks (small
  chunks die on per-write USB overhead), `write_timeout` so a hung screen
  can't freeze the loop, and a parser resync on connect.

Hard-won implementation notes (Polish): [docs/README.pl.md](docs/README.pl.md).

## License

MIT
