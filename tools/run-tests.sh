#!/usr/bin/env bash
# Runs the whole test suite - the shared runner does the work, see
# addons/shared/tools/run-tests.sh for what it runs and how.
cd "$(dirname "${BASH_SOURCE[0]}")/.." && exec bash addons/shared/tools/run-tests.sh
