#!/usr/bin/env bash
# Exports one of a game's presets (export_presets.cfg). Run from the app's
# project root:
#
#   bash addons/shared/tools/export.sh web       -> build/web/index.html
#   bash addons/shared/tools/export.sh windows   -> build/windows/<project name>.exe
#
# Needs the export templates for the installed Godot version. The web
# build is uploaded with tools/deploy/deploy.sh web.
set -euo pipefail

source "$(dirname "${BASH_SOURCE[0]}")/godot.sh"

[ -f project.godot ] || { echo "Run this from the app's project root." >&2; exit 2; }

case "${1:-}" in
web)
	mkdir -p build/web
	"$GODOT_BIN" --headless --path . --export-release "Web" build/web/index.html
	echo "build/web/ updated - upload with: deploy.sh web"
	;;
windows)
	# Named after the project, as set in project.godot.
	NAME="$(grep -m1 '^config/name=' project.godot | cut -d'"' -f2)"
	mkdir -p build/windows
	"$GODOT_BIN" --headless --path . --export-release "Windows Desktop" "build/windows/${NAME}.exe"
	echo "build/windows/${NAME}.exe updated"
	;;
*)
	echo "Usage: bash $0 {web|windows}" >&2
	exit 2
	;;
esac
