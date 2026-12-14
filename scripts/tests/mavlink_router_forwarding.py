#!/usr/bin/env python3
"""Exercise the packaged router with a virtual PX4 UART and a loopback GCS."""

import argparse
import os
import select
import socket
import subprocess
import tempfile
import tty
from pathlib import Path

# Fixed MAVLink 2 frames generated with pymavlink's common dialect. Keep these
# independent of the router headers so a change to their CRCs fails the test.
HEARTBEAT = bytes.fromhex("fd090000000101000000 00000000020c000303 b331")
# PX4 broadcasts ID 12904 with 54 payload bytes and CRC extra 77. The original
# v4 headers expect 150 and silently discard this frame.
OPEN_DRONE_ID_SYSTEM = bytes.fromhex(
    "fd360000010101683200"
    "000000000000000000007ac400007ac400007ac40100000001000000"
    "0000000000000000000000000000000000000000000000010101 9215"
)
GPS_RTCM_DATA = bytes.fromhex("fd0a000000ffbee90000 0008d300020001b6c34d c367")


def check_forwarding(router, uart, ground):
    # The router flushes the UART during startup. Retry until it is listening.
    ground.settimeout(0.1)
    for _ in range(50):
        if router.poll() is not None:
            raise RuntimeError(f"Router exited with status {router.returncode}")
        uart.write(HEARTBEAT)
        try:
            frame, peer = ground.recvfrom(1024)
            break
        except TimeoutError:
            continue
    else:
        raise TimeoutError("No PX4 HEARTBEAT received")
    if frame != HEARTBEAT:
        raise AssertionError("HEARTBEAT changed in transit")

    uart.write(OPEN_DRONE_ID_SYSTEM)
    ground.settimeout(2)
    try:
        while frame == HEARTBEAT:  # A retry may still be in flight.
            frame = ground.recv(1024)
    except TimeoutError as error:
        raise TimeoutError("No OPEN_DRONE_ID_SYSTEM received, check CRC extra 77") from error
    if frame != OPEN_DRONE_ID_SYSTEM:
        raise AssertionError("OPEN_DRONE_ID_SYSTEM changed in transit")

    ground.sendto(GPS_RTCM_DATA, peer)
    received = b""
    while len(received) < len(GPS_RTCM_DATA):
        if not select.select([uart], [], [], 2)[0]:
            raise TimeoutError("Incomplete GPS_RTCM_DATA on the UART")
        received += uart.read(1024)
    if received != GPS_RTCM_DATA:
        raise AssertionError("GPS_RTCM_DATA changed in transit")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("router", help="Path to mavlink-routerd")
    args = parser.parse_args()
    master, slave = os.openpty()
    with (
        os.fdopen(master, "r+b", buffering=0) as uart,
        os.fdopen(slave, "rb") as port,
        tempfile.TemporaryDirectory() as tmp,
        socket.socket(type=socket.SOCK_DGRAM) as ground,
    ):
        tty.setraw(slave)
        ground.bind(("127.0.0.1", 0))
        # Override both config paths to avoid picking up any host endpoints.
        config = Path(tmp, "main.conf")
        config.write_text("[General]\nTcpServerPort=0\n")
        includes = Path(tmp, "config.d")
        includes.mkdir()
        cmd = [args.router, "-c", config, "-d", includes, "-t", "0", "-g", "error"]
        cmd += ["-e", f"127.0.0.1:{ground.getsockname()[1]}", f"{os.ttyname(port.fileno())}:921600"]
        with subprocess.Popen(cmd) as router:
            try:
                check_forwarding(router, uart, ground)
            finally:
                router.terminate()
    print("Passed PX4 HEARTBEAT, OPEN_DRONE_ID_SYSTEM and GPS_RTCM_DATA forwarding")


if __name__ == "__main__":
    main()
