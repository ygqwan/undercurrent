#!/bin/zsh
set -euo pipefail
exec /bin/zsh "${0:A:h}/scripts/install.sh" "$@"
