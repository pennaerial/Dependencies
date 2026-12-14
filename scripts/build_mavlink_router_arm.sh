#!/usr/bin/env bash
# Run on Ubuntu 24.04 ARM64, or pass --cross-file <Meson cross file> on a build host.
set -euo pipefail
umask 022
cd "$(dirname "$0")/.."

# v4's bundled headers reject PX4's OPEN_DRONE_ID_SYSTEM messages. This revision
# was generated from the same MAVLink XML as our PX4 checkout (33af200d25ec).
headers_rev=d1beb068135e069d3fe28a53fc171700a632e06a
headers=mavlink-router/modules/mavlink_c_library_v2
git submodule update --init --recursive -- mavlink-router
router_rev=$(git -C mavlink-router rev-parse HEAD)
if ! git -C "$headers" cat-file -e "$headers_rev^{commit}" 2>/dev/null; then
    git -C "$headers" fetch --depth=1 origin "$headers_rev"
fi

mkdir -p .build dist/mavlink-router
work=$(mktemp -d "$PWD/.build/mavlink-router.XXXXXXXX")
trap 'rm -rf -- "$work"' EXIT
# Keep the submodule pristine and retain git metadata for the version banner.
git clone --quiet --local --no-checkout mavlink-router "$work/src"
git -C "$work/src" checkout --quiet --detach "$router_rev"
git -C "$headers" archive "$headers_rev" | tar -x -C "$work/src/modules/mavlink_c_library_v2"

meson setup "$work/build" "$work/src" --buildtype=release \
    -Dsystemdsystemunitdir=/usr/lib/systemd/system "$@"
ninja -C "$work/build" -j "${JOBS:-4}" src/mavlink-routerd
binary="$work/build/src/mavlink-routerd"
if ! LC_ALL=C readelf -h "$binary" | grep -q 'Machine:.*AArch64'; then
    echo "Expected an ARM64 executable. Use an ARM64 runner or supply --cross-file." >&2
    exit 1
fi

# ROS owns the serial port, so leave out the upstream systemd service.
root="$work/package"
install -Dm644 packaging/mavlink-router/control "$root/DEBIAN/control"
install -Dm755 "$binary" "$root/usr/bin/mavlink-routerd"
install -Dm644 "$work/src/LICENSE" "$root/usr/share/doc/pennair-mavlink-router/copyright"

dpkg-deb --root-owner-group --build "$root" dist/mavlink-router/
cd dist/mavlink-router
printf 'mavlink-router %s\nc_library_v2 %s\n' "$router_rev" "$headers_rev" > source-revision.txt
sha256sum ./*.deb > SHA256SUMS
