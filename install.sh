#!/usr/bin/env bash
# Claude Panel - installer for Linux (tested on Ubuntu).
# Windows users: run install.bat instead.
set -u
cd "$(dirname "$(readlink -f "$0")")" || exit 1
BASE="$PWD"

echo "============================================"
echo "  Claude Panel - installer (Linux)"
echo "============================================"
echo

ask() {   # ask "question" -> 0 = yes
  local reply
  read -r -p "     $1 [Y/n] " reply
  case "${reply:-Y}" in [Yy]*) return 0 ;; *) return 1 ;; esac
}

# --- prerequisites -------------------------------------------------
if ! command -v node >/dev/null 2>&1; then
  echo "[!] Node.js not found."
  echo "    sudo apt install nodejs      (or use nvm / nodesource for a newer one)"
  exit 1
fi
PY="$(command -v python3 || true)"
if [ -z "$PY" ]; then
  echo "[!] python3 not found."
  echo "    sudo apt install python3"
  exit 1
fi
echo "[ok] Node.js $(node --version)"
echo "[ok] $("$PY" --version 2>&1)  ($PY)"

NODE_MAJOR="$(node -p 'process.versions.node.split(".")[0]')"
if [ "$NODE_MAJOR" -lt 18 ]; then
  echo "[!] Node.js 18+ required (fetch is used to read the usage API)."
  exit 1
fi

# --- python packages -----------------------------------------------
echo
echo "[1/4] Python packages (Pillow, pyserial)"
if "$PY" -c 'import PIL, serial' >/dev/null 2>&1; then
  echo "      already present"
else
  # Ubuntu 23.04+ oznacza systemowego Pythona jako "externally managed"
  # i odrzuca pip install - dystrybucyjne pakiety sa tam wlasciwa droga.
  if "$PY" -m pip install --user --quiet Pillow pyserial 2>/dev/null; then
    echo "      installed with pip --user"
  elif command -v apt >/dev/null 2>&1; then
    echo "      pip refused (PEP 668) - installing distro packages"
    sudo apt install -y python3-pil python3-serial || {
      echo "[!] could not install python3-pil / python3-serial"; exit 1; }
  else
    echo "[!] install Pillow and pyserial manually, then re-run install.sh"
    exit 1
  fi
  "$PY" -c 'import PIL, serial' || { echo "[!] packages still missing"; exit 1; }
fi

# --- claude code data ----------------------------------------------
echo
echo "[2/4] Claude Code data"
if [ -d "$HOME/.claude/projects" ]; then
  echo "      found $HOME/.claude/projects"
else
  echo "[!] $HOME/.claude/projects not found."
  echo "    Is Claude Code installed and used at least once on this machine?"
  echo "    The panel will run, but it will have nothing to show."
fi

# --- serial port ---------------------------------------------------
echo
echo "[3/4] USB screen"
PORT="$("$PY" - <<'EOF' 2>/dev/null
try:
    from turing import auto_detect
    print(auto_detect() or "")
except Exception:
    print("")
EOF
)"
if [ -n "$PORT" ]; then
  echo "      screen detected on $PORT"
  if [ -r "$PORT" ] && [ -w "$PORT" ]; then
    echo "      access rights OK"
  else
    echo "[!] no access to $PORT - the screen needs group 'dialout':"
    echo "        sudo usermod -aG dialout $USER"
    echo "    then log out and back in (or run: newgrp dialout)"
    if ask "Add $USER to the dialout group now"; then
      sudo usermod -aG dialout "$USER" &&
        echo "      done - log out and back in for it to take effect"
    fi
  fi
else
  echo "      no screen found (1A86:5722) - that is fine, plug it in any time;"
  echo "      it is auto-detected and the browser dashboard works without it"
fi

# --- autostart -----------------------------------------------------
echo
echo "[4/4] Autostart (systemd user services)"
UNITS="$HOME/.config/systemd/user"
if ! command -v systemctl >/dev/null 2>&1; then
  echo "      systemd not available - start by hand: ./panel-start.sh"
elif ask "Install and enable claude-panel services"; then
  mkdir -p "$UNITS"
  NODE_BIN="$(command -v node)"

  cat > "$UNITS/claude-panel-server.service" <<EOF
[Unit]
Description=Claude Panel - data server and browser dashboard
After=network.target

[Service]
Type=simple
WorkingDirectory=$BASE
ExecStart=$NODE_BIN server.js
Restart=always
RestartSec=5

[Install]
WantedBy=default.target
EOF

  # SIGTERM konczy render.py MIEDZY zapisami - twardy kill w polowie
  # bitmapy desynchronizuje parser ekranu i zostaja na nim smieci.
  cat > "$UNITS/claude-panel-screen.service" <<EOF
[Unit]
Description=Claude Panel - 3.5" USB screen
After=claude-panel-server.service
Wants=claude-panel-server.service

[Service]
Type=simple
WorkingDirectory=$BASE
Environment=PANEL_LANG=pl
ExecStart=$PY -u render.py --serial AUTO --interval 2 --blink 0.6 --tick 0.15
Restart=always
RestartSec=5
KillSignal=SIGTERM
TimeoutStopSec=15

[Install]
WantedBy=default.target
EOF

  systemctl --user daemon-reload
  systemctl --user enable --now claude-panel-server.service claude-panel-screen.service
  echo "      services enabled and started"
  echo "      logs:    journalctl --user -u claude-panel-screen -f"
  echo "      stop:    systemctl --user stop claude-panel-screen"
  if command -v loginctl >/dev/null 2>&1 &&
     [ "$(loginctl show-user "$USER" -p Linger --value 2>/dev/null)" != "yes" ]; then
    echo
    echo "      The services run only while you are logged in."
    if ask "Keep them running at boot without login (enable-linger)"; then
      sudo loginctl enable-linger "$USER" && echo "      linger enabled"
    fi
  fi
else
  echo "      skipped - start by hand: ./panel-start.sh"
fi

echo
echo "============================================"
echo " Done."
echo " - browser dashboard:  http://127.0.0.1:${PANEL_PORT:-4747}"
echo " - the 3.5\" USB screen can be plugged in at ANY time"
echo "   (auto-detected, reconnects by itself, panel works without it)"
echo " - screen language: PANEL_LANG=en in the service file, or"
echo "   --lang en when running render.py by hand"
echo "============================================"
