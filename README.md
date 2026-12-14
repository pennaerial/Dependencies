# Dependencies

Run `./build_all.sh` to build and install the DDS tools.

## Latest downloads

| Component | Latest successful build | Release details |
| --- | --- | --- |
| libcamera | [Download](https://github.com/pennaerial/Dependencies/releases/download/libcamera-latest/libcamera-pi4-noble-arm64.tar.gz) | [Release](https://github.com/pennaerial/Dependencies/releases/tag/libcamera-latest) |
| Micro XRCE-DDS Agent | [Download](https://github.com/pennaerial/Dependencies/releases/download/microxrceagent-latest/microxrceagent-pi4-noble-arm64.tar.gz) | [Release](https://github.com/pennaerial/Dependencies/releases/tag/microxrceagent-latest) |

Workflows update these links' assets after successful main-branch builds.
Each build is also preserved in a separate commit-tagged release.

## libcamera — Pi 4B / Ubuntu 24.04 ARM64

The [workflow](.github/workflows/libcamera.yml) builds the pinned Raspberry Pi
fork, tests the package in a fresh Ubuntu container, and publishes successful
`main` builds to a commit-tagged release and `libcamera-latest`. Camera capture must be tested on
the Pi. Includes `cam` with DRM/KMS preview support (no desktop required).
Use `cam -l` to list cameras, `cam -c 1 --capture=10 --file` for headless
capture, or `cam -c 1 --capture --display` with a locally connected monitor.

### Build locally

Run from this directory on Ubuntu 24.04 ARM64:

```bash
sudo apt-get update
sudo apt-get install -y devscripts equivs
sudo mk-build-deps --install --remove --tool 'apt-get -y --no-install-recommends' packaging/libcamera/debian/control
JOBS=4 ./scripts/build_libcamera_arm.sh
```

Output: `dist/libcamera/`. Use `JOBS=1` on low-memory devices.

### Install on the Pi

```bash
curl -fL -o libcamera-pi4-noble-arm64.tar.gz \
  https://github.com/pennaerial/Dependencies/releases/download/libcamera-latest/libcamera-pi4-noble-arm64.tar.gz
mkdir -p libcamera-package
tar -xzf libcamera-pi4-noble-arm64.tar.gz -C libcamera-package
cd libcamera-package
sha256sum -c SHA256SUMS
sudo apt-get update
sudo apt-get install --simulate ./pennair-libcamera-rpi_*.deb
sudo apt-get install ./pennair-libcamera-rpi_*.deb
```

`SHA256SUMS` verifies the package checksum; `source-revision.txt` records the
libcamera source commit. APT installs runtime dependencies.

Before installing, uninstall any previous source build from `/usr/local` using
its original build tree, and review APT's proposed package removals. Rebuild
`camera_ros` and any installed `rpicam-apps` against the new library. Use
`--skip-keys=libcamera` when running rosdep for this setup.

## MAVLink Router on Ubuntu 24.04 ARM64

The [router workflow](.github/workflows/mavlink-router.yml) builds one package
for the CM4, Pi 5 and CM5. The hardware launch owns the UART. The package
installs `/usr/bin/mavlink-routerd` without enabling a system service.

The router gitlink pins v4. The [build script](scripts/build_mavlink_router_arm.sh)
exports pre-generated C headers from `mavlink/c_library_v2` at `d1beb068`, which
matches PX4's MAVLink definitions at `33af200d`. The original v4 headers reject
PX4's `OPEN_DRONE_ID_SYSTEM` checksum. Review the header pin when upgrading PX4.

To build and test on Ubuntu 24.04 ARM64, run these commands from this repository.

```bash
sudo apt-get update
sudo apt-get install -y git build-essential meson ninja-build pkg-config
./scripts/build_mavlink_router_arm.sh
docker run --rm -v "$PWD/dist:/packages:ro" -v "$PWD/scripts/tests:/tests:ro" \
  ubuntu:24.04 bash /tests/mavlink_router_install.sh
```

The test installs the archive in a clean container and passes MAVLink frames
between a virtual UART and loopback UDP. It needs no flight controller.
Pull requests produce a downloadable Actions artifact. A successful build on
`main` publishes `mavlink-router-<version>/mavlink-router-noble-arm64.tar.gz`.
For a new build, bump the Debian revision in [control](packaging/mavlink-router/control)
and update both the version and release URL under `groups.prod.debs` in the
monorepo. Each version has its own release and is never overwritten.
