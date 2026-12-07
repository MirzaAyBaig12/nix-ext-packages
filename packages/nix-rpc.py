#!/usr/bin/env python3
"""Keep a NixOS Discord activity visible only when no other RPC app is active."""

import json
import os
import signal
import socket
import struct
import sys
import time
from pathlib import Path


POLL_SECONDS = 2
running = True


def stop(_signum, _frame):
    global running
    running = False


def ipc_socket():
    runtime = os.environ.get("XDG_RUNTIME_DIR", f"/run/user/{os.getuid()}")
    candidates = [Path(runtime) / f"discord-ipc-{i}" for i in range(10)]
    candidates += [Path("/tmp") / f"discord-ipc-{i}" for i in range(10)]
    for path in candidates:
        if path.exists():
            return path
    return None


def other_rpc_connected(own_pid):
    """Look for established client ends of Discord IPC sockets in /proc."""
    try:
        rows = Path("/proc/net/unix").read_text().splitlines()[1:]
    except OSError:
        return False
    listener_inodes = set()
    client_inodes = set()
    for row in rows:
        fields = row.split()
        # Columns are Num, RefCount, Protocol, Flags, Type, St, Inode, Path.
        if len(fields) < 8 or fields[4] != "0001" or "discord-ipc-" not in fields[7]:
            continue
        if fields[5] == "01":
            listener_inodes.add(fields[6])
        elif fields[5] == "03":
            client_inodes.add(fields[6])
    if not client_inodes:
        return False
    server_pids = set()
    for proc in Path("/proc").iterdir():
        if not proc.name.isdigit():
            continue
        try:
            for fd in (proc / "fd").iterdir():
                target = os.readlink(fd)
                if target.startswith("socket:[") and target[8:-1] in listener_inodes:
                    server_pids.add(int(proc.name))
                    break
        except (FileNotFoundError, PermissionError, ProcessLookupError):
            continue
    for proc in Path("/proc").iterdir():
        if not proc.name.isdigit() or int(proc.name) == own_pid or int(proc.name) in server_pids:
            continue
        try:
            for fd in (proc / "fd").iterdir():
                target = os.readlink(fd)
                if target.startswith("socket:[") and target[8:-1] in client_inodes:
                    return True
        except (FileNotFoundError, PermissionError, ProcessLookupError):
            continue
    return False


class DiscordIPC:
    def __init__(self, path, client_id):
        self.sock = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        self.sock.settimeout(2)
        self.sock.connect(str(path))
        self.send(0, {"v": 1, "client_id": client_id})
        self.read_frame()
        self.sock.settimeout(1)

    def send(self, opcode, payload):
        body = json.dumps(payload, separators=(",", ":")).encode()
        self.sock.sendall(struct.pack("<II", opcode, len(body)) + body)

    def read_frame(self):
        header = self.sock.recv(8)
        if len(header) != 8:
            raise OSError("short Discord IPC frame")
        opcode, length = struct.unpack("<II", header)
        data = b""
        while len(data) < length:
            chunk = self.sock.recv(length - len(data))
            if not chunk:
                raise OSError("Discord IPC closed")
            data += chunk
        return opcode, json.loads(data)

    def activity(self, activity):
        self.send(
            1,
            {
                "cmd": "SET_ACTIVITY",
                "args": {"pid": os.getpid(), "activity": activity},
                "nonce": str(time.time_ns()),
            },
        )

    def close(self):
        self.sock.close()


def install_timestamp():
    configured = os.environ.get("NIX_RPC_INSTALL_DATE")
    if configured:
        # Accept an ISO date or an ISO timestamp.
        import datetime

        return int(datetime.datetime.fromisoformat(configured).timestamp())
    # systemd creates machine-id on the first boot of an installation. Preserve
    # its timestamp instead of using boot time, which changes on every restart.
    return int(Path("/etc/machine-id").stat().st_mtime)


def main():
    client_id = os.environ.get("NIX_RPC_CLIENT_ID")
    if not client_id:
        print("nix-rpc: set NIX_RPC_CLIENT_ID to your Discord application ID", file=sys.stderr)
        return 2
    start = install_timestamp()
    signal.signal(signal.SIGTERM, stop)
    signal.signal(signal.SIGINT, stop)
    active = False
    client = None
    activity = {"timestamps": {"start": start}}
    while running:
        try:
            path = ipc_socket()
            if path is None:
                if client:
                    client.close()
                client = None
                active = False
            else:
                if client is None:
                    client = DiscordIPC(path, client_id)
                    active = False
                present = not other_rpc_connected(os.getpid())
                if present != active:
                    client.activity(activity if present else None)
                    active = present
        except (OSError, ValueError, json.JSONDecodeError):
            if client:
                client.close()
            client = None
            active = False
        time.sleep(POLL_SECONDS)
    if client:
        try:
            client.activity(None)
        except OSError:
            pass
        client.close()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
