#!/usr/bin/env bash
# Exports the web or the Windows build - see addons/shared/tools/export.sh.
#   bash tools/export.sh web
#   bash tools/export.sh windows
cd "$(dirname "${BASH_SOURCE[0]}")/.." && exec bash addons/shared/tools/export.sh "$@"
