# Shared values. Every other script loads this file.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CONF="$ROOT/config"
RUN=/run/almassar              # generated files: keys, passwords, leases, pid files
DEPARTMENTS="purchases clients hr"
declare -A GW=( [purchases]=172.17.1.1 [clients]=172.17.4.1 [hr]=172.17.6.1 )
SERVER=172.17.0.2
in_ns() { ip netns exec "$@"; }

[ "$(id -u)" -eq 0 ] || { echo "Run as root."; exit 1; }
