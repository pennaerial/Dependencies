#!/usr/bin/env bash
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive

apt-get update
apt-get install -y --no-install-recommends /packages/pennair-mavlink-router_*_arm64.deb
mavlink-routerd --version
dependencies=$(ldd /usr/bin/mavlink-routerd)
printf '%s\n' "$dependencies"
if [[ "$dependencies" == *"not found"* ]]; then
    echo "MAVLink Router has missing runtime libraries." >&2
    exit 1
fi
