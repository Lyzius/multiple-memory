#!/usr/bin/env bash
# One-time setup for ONE game on an Ubuntu VM - runs ON the VM. Don't call
# this directly; `deploy.sh setup` pipes it over ssh with the settings from
# the app's tools/deploy/deploy.env.
#
# Safe to run for a second, third, ... game on the same VM, and safe to
# re-run: every game gets its own systemd service, its own project and web
# directory, and its own nginx site + certificate for its own domain.
# Nothing that belongs to another game is touched; an already installed
# Godot binary is reused.
#
# Settings (environment):
#   APP_NAME         short id, e.g. "multiple-memory" (service/dir names)
#   APP_TITLE        readable name for the service description
#   PORT             local port the game server listens on
#   DOMAIN           optional; enables web hosting + wss:// for that domain
#   SECRET_ENV_NAME  optional; name of an environment variable the server
#                    reads a secret from. A random value is generated once
#                    into /etc/<APP_NAME>.env and never overwritten.
#   GODOT_VERSION    only used if no Godot is installed yet
#   CERTBOT_EMAIL    optional contact address for Let's Encrypt

set -euo pipefail

: "${APP_NAME:?APP_NAME missing}"
: "${PORT:?PORT missing}"
APP_TITLE="${APP_TITLE:-$APP_NAME}"
DOMAIN="${DOMAIN:-}"
SECRET_ENV_NAME="${SECRET_ENV_NAME:-}"
GODOT_VERSION="${GODOT_VERSION:-4.7.2-stable}"

PROJECT_DIR="/opt/${APP_NAME}"
WEB_ROOT="/var/www/${APP_NAME}"
SERVICE="${APP_NAME}-server"
ENV_FILE="/etc/${APP_NAME}.env"
GODOT_BIN="/usr/local/bin/godot"
RUN_USER="$(whoami)"

if [ -x "$GODOT_BIN" ]; then
    echo "== Godot already installed: $("$GODOT_BIN" --version 2>/dev/null || echo unknown) =="
else
    case "$(uname -m)" in
        aarch64|arm64) GODOT_ARCH="arm64" ;;
        *) GODOT_ARCH="x86_64" ;;
    esac
    GODOT_ZIP="Godot_v${GODOT_VERSION}_linux.${GODOT_ARCH}.zip"
    echo "== Installing Godot ${GODOT_VERSION} (${GODOT_ARCH}) =="
    sudo apt-get update -y
    sudo apt-get install -y unzip
    curl -fL -o "/tmp/${GODOT_ZIP}" "https://github.com/godotengine/godot/releases/download/${GODOT_VERSION}/${GODOT_ZIP}"
    sudo unzip -o "/tmp/${GODOT_ZIP}" -d /tmp/godot-extract
    sudo mv "/tmp/godot-extract/Godot_v${GODOT_VERSION}_linux.${GODOT_ARCH}" "$GODOT_BIN"
    sudo chmod +x "$GODOT_BIN"
    sudo rm -rf "/tmp/${GODOT_ZIP}" /tmp/godot-extract
fi

echo "== Preparing ${PROJECT_DIR} =="
sudo mkdir -p "$PROJECT_DIR"
sudo chown "${RUN_USER}:${RUN_USER}" "$PROJECT_DIR"

if [ -n "$SECRET_ENV_NAME" ]; then
    if sudo test -f "$ENV_FILE"; then
        echo "== ${ENV_FILE} exists - keeping its ${SECRET_ENV_NAME} =="
    else
        echo "== Generating ${SECRET_ENV_NAME} into ${ENV_FILE} =="
        echo "${SECRET_ENV_NAME}=$(head -c 18 /dev/urandom | base64 | tr -d '/+=')" | sudo tee "$ENV_FILE" > /dev/null
        sudo chmod 600 "$ENV_FILE"
    fi
fi

echo "== Installing systemd service ${SERVICE} =="
# The leading "-" makes the environment file optional.
sudo tee "/etc/systemd/system/${SERVICE}.service" > /dev/null <<UNIT
[Unit]
Description=${APP_TITLE} game server
After=network.target

[Service]
Type=simple
User=${RUN_USER}
WorkingDirectory=${PROJECT_DIR}
EnvironmentFile=-${ENV_FILE}
ExecStart=${GODOT_BIN} --headless --path ${PROJECT_DIR} --script res://server/main.gd -- --port=${PORT} --bind=127.0.0.1
Restart=always
RestartSec=5

[Install]
WantedBy=multi-user.target
UNIT
sudo systemctl daemon-reload
sudo systemctl enable "$SERVICE"

if [ -z "$DOMAIN" ]; then
    echo "== No DOMAIN set - skipping nginx/HTTPS. The server only listens on 127.0.0.1:${PORT}. =="
else
    echo "== Web hosting + wss:// for ${DOMAIN} =="
    # The game server itself is never exposed: nginx terminates TLS and
    # forwards /ws to it. A browser page served over https may only open
    # wss:// sockets, and Godot's web export needs https to run at all.
    sudo apt-get install -y nginx certbot python3-certbot-nginx
    sudo mkdir -p "$WEB_ROOT"
    sudo chown "${RUN_USER}:${RUN_USER}" "$WEB_ROOT"
    if [ ! -f "${WEB_ROOT}/index.html" ]; then
        echo "<!doctype html><title>${APP_TITLE}</title><p>${APP_TITLE}: Server läuft. Der Web-Build ist noch nicht hochgeladen.</p>" > "${WEB_ROOT}/index.html"
    fi

    SITE="/etc/nginx/sites-available/${APP_NAME}"
    if [ ! -f "$SITE" ]; then
        # Cache headers: the web export uses fixed file names, so without
        # revalidation a browser would keep serving an old build after an
        # upload. HTML is never stored at all.
        sudo tee "$SITE" > /dev/null <<NGINX
server {
    listen 80;
    listen [::]:80;
    server_name ${DOMAIN};

    root ${WEB_ROOT};
    index index.html;
    add_header Cache-Control "no-cache";
    location ~* \\.html\$ { add_header Cache-Control "no-store"; }

    location /ws {
        proxy_pass http://127.0.0.1:${PORT};
        proxy_http_version 1.1;
        proxy_set_header Upgrade \$http_upgrade;
        proxy_set_header Connection "upgrade";
        proxy_set_header Host \$host;
        proxy_read_timeout 3600s;
    }
}
NGINX
        sudo ln -sf "$SITE" "/etc/nginx/sites-enabled/${APP_NAME}"
    fi
    sudo nginx -t
    sudo systemctl reload nginx

    if command -v ufw > /dev/null && sudo ufw status | grep -q "Status: active"; then
        sudo ufw allow 80/tcp
        sudo ufw allow 443/tcp
    fi

    # Needs DOMAIN to already resolve to this VM - Let's Encrypt checks it.
    if sudo certbot --nginx -d "$DOMAIN" --non-interactive --agree-tos \
            -m "${CERTBOT_EMAIL:-${RUN_USER}@localhost}" --redirect; then
        echo "HTTPS ready: https://${DOMAIN}/  (game server: wss://${DOMAIN}/ws)"
    else
        echo "!! certbot failed - does ${DOMAIN} point at this VM's public IP yet?"
        echo "!! Fix the DNS entry, then run 'deploy.sh setup' again."
    fi
fi

echo "== Setup done. Next: deploy.sh server =="
