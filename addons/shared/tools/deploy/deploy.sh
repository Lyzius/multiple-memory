#!/usr/bin/env bash
# Brings a game's server (and web build) onto a VM. Run from the dev
# machine, in the app's project root:
#
#   SERVER_HOST=<vm-ip> SSH_KEY=<private-key> bash addons/shared/tools/deploy/deploy.sh <command>
#
# Commands:
#   setup    once per game per VM: Godot, systemd service, nginx site and
#            HTTPS certificate for the game's domain (see setup-vm.sh)
#   server   upload the project and (re)start the game server
#   web      upload the web export (build/web/) to the game's web root
#   secret   print the secret generated for SECRET_ENV_NAME on the VM
#            (the value alone, ready to be typed in)
#   status   show the service's state and its last log lines
#
# What is specific to the game comes from its tools/deploy/deploy.env
# (APP_NAME, APP_TITLE, PORT, DOMAIN, SECRET_ENV_NAME) - see setup-vm.sh.
# SERVER_HOST/SSH_KEY are deliberately not stored anywhere: they belong to
# whichever VM you deploy to, not to the project.
#
# DUCKDNS_TOKEN (optional, `setup` only): if DOMAIN is a *.duckdns.org
# name, point it at SERVER_HOST first, so the certificate can be issued
# in the same run.
#
# tar+scp instead of rsync: git-bash on Windows ships no rsync.

set -euo pipefail

COMMAND="${1:-}"
ENV_FILE="tools/deploy/deploy.env"
[ -f "$ENV_FILE" ] || { echo "Run this from the app's project root - ${ENV_FILE} not found." >&2; exit 2; }
# shellcheck disable=SC1090
source "$ENV_FILE"

: "${APP_NAME:?APP_NAME missing in ${ENV_FILE}}"
: "${PORT:?PORT missing in ${ENV_FILE}}"
: "${SERVER_HOST:?Set SERVER_HOST to the VM public IP}"
: "${SSH_KEY:?Set SSH_KEY to the path of your private key}"
APP_TITLE="${APP_TITLE:-$APP_NAME}"
DOMAIN="${DOMAIN:-}"
SECRET_ENV_NAME="${SECRET_ENV_NAME:-}"
SERVER_USER="${SERVER_USER:-ubuntu}"
REMOTE="${SERVER_USER}@${SERVER_HOST}"
PROJECT_DIR="/opt/${APP_NAME}"
WEB_ROOT="/var/www/${APP_NAME}"
SERVICE="${APP_NAME}-server"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

remote() { ssh -i "$SSH_KEY" "$REMOTE" "$@"; }

case "$COMMAND" in
setup)
    if [ -n "${DUCKDNS_TOKEN:-}" ] && [[ "$DOMAIN" == *.duckdns.org ]]; then
        echo "== Pointing ${DOMAIN} at ${SERVER_HOST} =="
        curl -fsS "https://www.duckdns.org/update?domains=${DOMAIN%.duckdns.org}&token=${DUCKDNS_TOKEN}&ip=${SERVER_HOST}"
        echo
    fi
    remote "APP_NAME='${APP_NAME}' APP_TITLE='${APP_TITLE}' PORT='${PORT}' DOMAIN='${DOMAIN}' SECRET_ENV_NAME='${SECRET_ENV_NAME}' CERTBOT_EMAIL='${CERTBOT_EMAIL:-}' bash -s" < "${SCRIPT_DIR}/setup-vm.sh"
    ;;
server)
    TMP_TAR="$(mktemp -u).tar.gz"
    tar czf "$TMP_TAR" --exclude='.godot' --exclude='.import' --exclude='build' --exclude='builds' --exclude='.git' --exclude='.claude' .
    echo "== Uploading project to ${REMOTE}:${PROJECT_DIR} =="
    scp -i "$SSH_KEY" "$TMP_TAR" "${REMOTE}:/tmp/${APP_NAME}.tar.gz"
    rm -f "$TMP_TAR"
    # .godot/ is not uploaded, so the class_name registry has to be rebuilt
    # on the VM before the server script can resolve any class.
    remote "tar xzf /tmp/${APP_NAME}.tar.gz -C ${PROJECT_DIR} && rm /tmp/${APP_NAME}.tar.gz \
        && (godot --headless --path ${PROJECT_DIR} --import > /dev/null 2>&1 || true) \
        && sudo systemctl restart ${SERVICE} && sleep 2 && sudo systemctl status ${SERVICE} --no-pager | head -12"
    if [ -n "$DOMAIN" ]; then echo "== Server reachable at wss://${DOMAIN}/ws =="; fi
    ;;
web)
    [ -f build/web/index.html ] || { echo "build/web/index.html missing - export the 'Web' preset first." >&2; exit 1; }
    TMP_TAR="$(mktemp -u).tar.gz"
    tar czf "$TMP_TAR" -C build/web .
    echo "== Uploading web build to ${REMOTE}:${WEB_ROOT} =="
    scp -i "$SSH_KEY" "$TMP_TAR" "${REMOTE}:/tmp/${APP_NAME}-web.tar.gz"
    rm -f "$TMP_TAR"
    remote "rm -f ${WEB_ROOT}/* && tar xzf /tmp/${APP_NAME}-web.tar.gz -C ${WEB_ROOT} && rm /tmp/${APP_NAME}-web.tar.gz"
    if [ -n "$DOMAIN" ]; then echo "== Web build at https://${DOMAIN}/ =="; fi
    ;;
secret)
    # Only the value - the file's line is NAME=value, and the name is not
    # part of what gets typed in as the password.
    remote "sudo sed -n 's/^[^=]*=//p' /etc/${APP_NAME}.env"
    ;;
status)
    remote "sudo systemctl status ${SERVICE} --no-pager | head -12; sudo journalctl -u ${SERVICE} -n 20 --no-pager"
    ;;
*)
    echo "Usage: SERVER_HOST=<ip> SSH_KEY=<key> bash $0 {setup|server|web|secret|status}" >&2
    exit 2
    ;;
esac
