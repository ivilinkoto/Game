#!/usr/bin/env bash
# Обновява VPS-а: код от GitHub, сървър на играта, сайт и най-новия APK.
#
#   deploy           – ръчно (като root); показва какво прави
#   deploy --auto    – пуска се сам на всеки 2 минути (услугата cargo-deploy.timer);
#                      не прави нищо, ако няма нов код или нова версия на APK-то
#
# Първото пускане на тази версия еднократно премахва стария SA-MP сървър (open.mp),
# инсталира уеб сървъра (nginx) за сайта и включва автоматичното обновяване.
set -euo pipefail

# Целият код е във функции, защото git обновява и този файл, докато се изпълнява.

REPO_DIR="$(cd "$(dirname "$(readlink -f "$0")")/.." && pwd)"
BRANCH="${BRANCH:-ccr-9762dda4-kqdp20}"
GITHUB_REPO="ivilinkoto/Game"
WEB_ROOT="/var/www/cargostate"
STATE_DIR="/var/lib/cargostate"
AUTO=0
[ "${1:-}" = "--auto" ] && AUTO=1

say() { if [ "$AUTO" = 0 ] || [ "${CHANGED:-0}" = 1 ]; then echo "$@"; fi; }

repo_user() { stat -c %U "$REPO_DIR"; }

git_as_owner() { runuser -u "$(repo_user)" -- git -C "$REPO_DIR" "$@"; }


# ------------------------------------------------------------------ 1. код

update_code() {
    local before after
    before="$(git_as_owner rev-parse HEAD)"
    git_as_owner fetch --quiet origin "$BRANCH"
    after="$(git_as_owner rev-parse "origin/$BRANCH")"
    if [ "$before" != "$after" ]; then
        CHANGED=1
        echo "==> Нов код: $(git_as_owner log -1 --format='%h %s' "$after")"
        git_as_owner reset --hard --quiet "$after"
        # Пускаме наново вече обновената версия на този скрипт
        DEPLOY_REEXEC=1 DEPLOY_CHANGED=1 exec bash "$REPO_DIR/scripts/deploy.sh" "$@"
    fi
}


# ------------------------------------------------------------------ 2. премахване на SA-MP (еднократно)

remove_samp() {
    [ -f "$STATE_DIR/samp-removed" ] && return 0
    CHANGED=1
    echo "==> Премахване на стария SA-MP сървър (open.mp)"
    if systemctl list-unit-files omp.service >/dev/null 2>&1 && systemctl cat omp.service >/dev/null 2>&1; then
        systemctl stop omp.service 2>/dev/null || true
        systemctl disable --quiet omp.service 2>/dev/null || true
    fi
    rm -f /etc/systemd/system/omp.service
    systemctl daemon-reload
    local server_dir="/home/omp/Server"
    if [ -d "$server_dir" ]; then
        # малко резервно копие само на базата с профилите (за всеки случай)
        local backup="/root/samp-backup-$(date +%Y%m%d-%H%M).tar.gz"
        if ls "$server_dir"/scriptfiles/*.db >/dev/null 2>&1; then
            tar -czf "$backup" -C "$server_dir" scriptfiles/ 2>/dev/null && echo "    резервно копие на базата: $backup"
        fi
        rm -rf "$server_dir"
        echo "    изтрит $server_dir"
    fi
    rm -rf /home/omp/hotfix
    if command -v ufw >/dev/null && ufw status | grep -q "Status: active"; then
        ufw delete allow 7777/udp >/dev/null 2>&1 || true
        ufw delete allow 7777 >/dev/null 2>&1 || true
    fi
    mkdir -p "$STATE_DIR"
    touch "$STATE_DIR/samp-removed"
    echo "    готово – остана само CARGO STATE (Godot)"
}


# ------------------------------------------------------------------ 3. автоматично обновяване

setup_timer() {
    local svc=/etc/systemd/system/cargo-deploy.service
    local tmr=/etc/systemd/system/cargo-deploy.timer
    local want_svc want_tmr
    want_svc="[Unit]
Description=CARGO STATE - автоматично обновяване от GitHub
After=network-online.target

[Service]
Type=oneshot
ExecStart=/bin/bash $REPO_DIR/scripts/deploy.sh --auto"
    want_tmr="[Unit]
Description=CARGO STATE - проверка за обновяване на всеки 2 минути

[Timer]
OnBootSec=1min
OnUnitActiveSec=2min
Persistent=true

[Install]
WantedBy=timers.target"
    if [ ! -f "$svc" ] || [ "$(cat "$svc")" != "$want_svc" ] || [ ! -f "$tmr" ] || [ "$(cat "$tmr")" != "$want_tmr" ]; then
        CHANGED=1
        echo "==> Автоматично обновяване (на всеки 2 минути)"
        echo "$want_svc" > "$svc"
        echo "$want_tmr" > "$tmr"
        systemctl daemon-reload
        systemctl enable --now --quiet cargo-deploy.timer
    fi
}


# ------------------------------------------------------------------ 4. сайт

setup_web() {
    if ! command -v nginx >/dev/null; then
        CHANGED=1
        echo "==> Инсталиране на уеб сървъра (nginx)"
        DEBIAN_FRONTEND=noninteractive apt-get -y -qq install nginx >/dev/null
    fi
    local conf=/etc/nginx/sites-available/cargostate
    local want
    want='server {
    listen 80 default_server;
    listen [::]:80 default_server;
    server_name _;
    root /var/www/cargostate;
    index index.html;

    location = /downloads/version.json {
        add_header Cache-Control "no-cache";
        default_type application/json;
    }
    location ~ \.apk$ {
        types { }
        default_type application/vnd.android.package-archive;
        add_header Content-Disposition "attachment; filename=cargostate.apk";
    }
    location / {
        try_files $uri $uri/ =404;
    }
    gzip on;
    gzip_types text/css application/javascript application/json image/svg+xml;
}'
    if [ ! -f "$conf" ] || [ "$(cat "$conf")" != "$want" ]; then
        CHANGED=1
        echo "==> Настройка на сайта"
        echo "$want" > "$conf"
        ln -sf "$conf" /etc/nginx/sites-enabled/cargostate
        rm -f /etc/nginx/sites-enabled/default
        if nginx -t >/dev/null 2>&1; then
            systemctl enable --quiet nginx
            systemctl reload nginx 2>/dev/null || systemctl restart nginx
        else
            echo "    ВНИМАНИЕ: грешка в настройките на nginx:"
            nginx -t || true
        fi
    fi
    # 80 – сайтът; 443 се отказва веднага (без домейн няма https), иначе браузърите,
    # които първо опитват https://, чакат до изтичане на времето вместо да минат на http://
    if command -v ufw >/dev/null && ufw status | grep -q "Status: active"; then
        ufw status | grep -q "^80/tcp .*ALLOW" || ufw allow 80/tcp >/dev/null
        if ! ufw status | grep -q "^443/tcp .*REJECT"; then
            CHANGED=1
            ufw reject 443/tcp >/dev/null && echo "==> Порт 443 отказва веднага (браузърите минават на http://)"
        fi
    fi
    systemctl is-active --quiet nginx || systemctl start nginx || true
    # файловете на сайта (без папката downloads, там е APK-то)
    mkdir -p "$WEB_ROOT/downloads"
    if [ "${DEPLOY_CHANGED:-0}" = 1 ] || [ ! -f "$WEB_ROOT/index.html" ]; then
        cp -r "$REPO_DIR/site/." "$WEB_ROOT/"
        say "==> Сайтът е обновен"
    fi
}


# ------------------------------------------------------------------ 5. най-новият APK

update_apk() {
    local tmp latest have
    tmp="$(mktemp -d)"
    if ! curl -fsSL --max-time 20 -o "$tmp/version.json" \
         "https://github.com/$GITHUB_REPO/releases/latest/download/version.json"; then
        rm -rf "$tmp"
        return 0          # още няма издадена версия или няма връзка
    fi
    latest="$(python3 -c 'import json,sys;print(json.load(open(sys.argv[1]))["build"])' "$tmp/version.json" 2>/dev/null || echo 0)"
    have="$(python3 -c 'import json,sys;print(json.load(open(sys.argv[1]))["build"])' "$WEB_ROOT/downloads/version.json" 2>/dev/null || echo 0)"
    if [ "$latest" -gt "$have" ]; then
        CHANGED=1
        echo "==> Нова версия на играта (build $latest) – изтегляне на APK"
        if curl -fsSL --max-time 600 -o "$tmp/cargostate.apk" \
             "https://github.com/$GITHUB_REPO/releases/download/build-$latest/cargostate.apk"; then
            mv "$tmp/cargostate.apk" "$WEB_ROOT/downloads/cargostate.apk"
            mv "$tmp/version.json" "$WEB_ROOT/downloads/version.json"
            chmod 644 "$WEB_ROOT/downloads/"*
            echo "    сайтът вече раздава build $latest"
        else
            echo "    ВНИМАНИЕ: APK-то не се изтегли, ще опитам пак след 2 минути"
        fi
    fi
    rm -rf "$tmp"
}


# ------------------------------------------------------------------ 6. сървър на играта

update_game_server() {
    local deployed=""
    [ -f "$STATE_DIR/game-commit" ] && deployed="$(cat "$STATE_DIR/game-commit")"
    local head
    head="$(git_as_owner rev-parse HEAD)"
    local need=0
    if [ -z "$deployed" ] || ! systemctl is-active --quiet cargogame; then
        need=1
    elif ! git_as_owner diff --quiet "$deployed" "$head" -- godot/ scripts/install-game-server.sh 2>/dev/null; then
        need=1
    fi
    [ "$need" = 0 ] && return 0
    CHANGED=1
    echo "==> Сървър на играта"
    if REPO_DIR="$REPO_DIR" GAME_USER="$(repo_user)" bash "$REPO_DIR/scripts/install-game-server.sh"; then
        systemctl restart cargogame
        sleep 2
        if systemctl is-active --quiet cargogame; then
            echo "    работи на UDP порт 7780"
            echo "$head" > "$STATE_DIR/game-commit"
        else
            echo "    ВНИМАНИЕ: сървърът на играта не тръгна. Последни редове:"
            journalctl -u cargogame -n 15 --no-pager || true
        fi
    else
        echo "    ВНИМАНИЕ: сървърът на играта не се инсталира."
    fi
}


main() {
    if [ "$(id -u)" != "0" ]; then
        echo "Пусни deploy като root."
        exit 1
    fi
    exec 9>/run/cargo-deploy.lock
    flock -n 9 || { [ "$AUTO" = 1 ] || echo "Друго обновяване вече тече."; exit 0; }
    CHANGED="${DEPLOY_CHANGED:-0}"
    mkdir -p "$STATE_DIR"

    if [ "${DEPLOY_REEXEC:-}" != "1" ]; then
        flock -u 9
        update_code "$@"
        flock -n 9 || exit 0
    fi

    remove_samp
    setup_timer
    setup_web
    update_apk
    update_game_server

    if [ "$AUTO" = 0 ]; then
        local ip
        ip="$(curl -fsS --max-time 5 https://api.ipify.org 2>/dev/null || hostname -I | awk '{print $1}')"
        echo "==> ГОТОВО"
        echo "    Сайт:          http://$ip/"
        echo "    Сървър (игра): $ip:7780"
        echo "    Обновяването вече става само; лог: journalctl -u cargo-deploy -f"
    fi
}

main "$@"
exit
