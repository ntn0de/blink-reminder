#!/bin/bash
set -euo pipefail
exec "$(dirname "$0")/macos/build.sh" "$@"
