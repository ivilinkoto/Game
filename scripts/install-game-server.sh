#!/usr/bin/env bash
# Инсталира сървъра на собствената игра CARGO STATE (Godot, без графика)
# като услуга cargogame. deploy го пуска сам при всяко обновяване.
#
# Ръчно (като root):  bash scripts/install-game-server.sh
# Лог на сървъра:     journalctl -u cargogame -f
set -euo pipefail

REPO_DIR="${REPO_DIR:-/home/omp/cargo}"
GODOT_VERSION="${GODOT_VERSION:-4.3}"
GAME_PORT="${GAME_PORT:-7780}"
GAME_USER="${GAME_USER:-omp}"
DATA_DIR="${DATA_DIR:-/home/omp/cargogame-data}"     # профили на играчите и ключът за входа
BIN="/opt/godot/godot-$GODOT_VERSION"

if [ ! -x "$BIN" ]; then
    echo "    изтегляне на Godot $GODOT_VERSION (без графика се ползва същата програма)"
    command -v unzip >/dev/null || apt-get -y install unzip
    TMP="$(mktemp -d)"
    trap 'rm -rf "$TMP"' EXIT
    curl -fsSL -o "$TMP/godot.zip" \
        "https://github.com/godotengine/godot/releases/download/${GODOT_VERSION}-stable/Godot_v${GODOT_VERSION}-stable_linux.x86_64.zip"
    unzip -q "$TMP/godot.zip" -d "$TMP"
    mkdir -p /opt/godot
    mv "$TMP/Godot_v${GODOT_VERSION}-stable_linux.x86_64" "$BIN"
    chmod +x "$BIN"
fi

mkdir -p "$DATA_DIR"
chown "$GAME_USER": "$DATA_DIR"
chmod 700 "$DATA_DIR"

UNIT=/etc/systemd/system/cargogame.service
NEW_UNIT="$(cat <<UNIT
[Unit]
Description=CARGO STATE - сървър на играта (Godot)
After=network.target

[Service]
User=$GAME_USER
WorkingDirectory=$REPO_DIR/godot
ExecStart=$BIN --headless --path $REPO_DIR/godot -- --server --port=$GAME_PORT --data=$DATA_DIR
Restart=always
RestartSec=5

[Install]
WantedBy=multi-user.target
UNIT
)"
if [ ! -f "$UNIT" ] || [ "$(cat "$UNIT")" != "$NEW_UNIT" ]; then
    echo "$NEW_UNIT" > "$UNIT"
    systemctl daemon-reload
    systemctl enable --quiet cargogame
    echo "    услугата cargogame е записана"
fi

# Отваряне на порта, ако има активна защитна стена (ufw)
if command -v ufw >/dev/null && ufw status | grep -q "Status: active"; then
    if ! ufw status | grep -q "^$GAME_PORT/udp"; then
        ufw allow "$GAME_PORT/udp" >/dev/null
        echo "    отворен UDP порт $GAME_PORT в ufw"
    fi
fi
