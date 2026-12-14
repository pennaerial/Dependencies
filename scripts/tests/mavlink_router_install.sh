#!/usr/bin/env bash
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive

cd "$(mktemp -d)"
tar -xzf /packages/mavlink-router-noble-arm64.tar.gz
sha256sum -c SHA256SUMS
# Minimal Ubuntu containers can exclude /usr/share/doc during installation.
dpkg-deb --fsys-tarfile ./pennair-mavlink-router_*_arm64.deb |
    tar -xOf - ./usr/share/doc/pennair-mavlink-router/source-revision.txt |
    cmp source-revision.txt -
apt-get update
apt-get install -y --no-install-recommends ./pennair-mavlink-router_*_arm64.deb python3
mavlink-routerd --version
python3 /tests/mavlink_router_forwarding.py /usr/bin/mavlink-routerd
