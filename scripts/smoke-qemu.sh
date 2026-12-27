#!/usr/bin/env bash
# Automated entry observation: boots the ISO until the CPU reaches Cerune's main.
# This is *not* a serial/console test and not evidence for later OS features.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BUILD="${BUILD_DIR:-$ROOT/build}"
report=false
if [[ $# == 1 && $1 == --report ]]; then
  report=true
elif [[ $# != 0 ]]; then
  echo 'usage: smoke-qemu.sh [--report]' >&2
  exit 2
fi
command -v timeout >/dev/null
command -v gdb >/dev/null
command -v qemu-system-x86_64 >/dev/null
test -f "$BUILD/liseos.iso" || { echo "missing ISO: bash scripts/iso.sh" >&2; exit 1; }
test -f "$BUILD/liseos.elf"

QEMU_LOG="$BUILD/qemu-smoke.log"
GDB_LOG="$BUILD/gdb-smoke.log"
# Snapshot the exact boot media. Keep the unauthenticated debugger and
# monitor sockets inside a private directory for this run.
QEMU_PID=
SESSION="$(mktemp -d /tmp/liseos-boot.XXXXXXXX)"
MONITOR_SOCKET="$SESSION/monitor.sock"
GDB_SOCKET="$SESSION/gdb.sock"
cleanup() {
    if [[ -n "$QEMU_PID" ]]; then
        kill "$QEMU_PID" 2>/dev/null || :
        wait "$QEMU_PID" 2>/dev/null || :
    fi
    rm -f -- "$MONITOR_SOCKET" "$GDB_SOCKET" "$SESSION/boot.iso" "$SESSION/kernel.elf"
    rmdir -- "$SESSION"
}
trap cleanup EXIT
cp "$BUILD/liseos.iso" "$SESSION/boot.iso"
xorriso -osirrox on -indev "$SESSION/boot.iso" -extract /boot/liseos.elf "$SESSION/kernel.elf"
cmp "$BUILD/liseos.elf" "$SESSION/kernel.elf"
python3 "$ROOT/scripts/audit_elf.py" --kernel "$SESSION/kernel.elf"
qemu-system-x86_64 -machine q35 -m 256M -cdrom "$SESSION/boot.iso" -boot d -nic none \
  -display none -serial none -no-reboot -S \
  -monitor "unix:$MONITOR_SOCKET,server=on,wait=off" \
  -d guest_errors,unimp -D "$BUILD/qemu-debug.log" \
  -debugcon "file:$BUILD/qemu-debugcon.log" -global isa-debugcon.iobase=0xe9 \
  -chardev "socket,path=$GDB_SOCKET,server=on,wait=off,id=debugger" -gdb chardev:debugger >"$QEMU_LOG" 2>&1 &
QEMU_PID=$!
for _ in {1..100}; do
    [[ -S "$GDB_SOCKET" ]] && break
    kill -0 "$QEMU_PID"
    sleep 0.1
done
test -S "$GDB_SOCKET"

timeout 25s gdb -q -nx -batch \
  -ex "file $SESSION/kernel.elf" \
  -ex "set pagination off" \
  -ex "set confirm off" \
  -ex "set architecture i386:x86-64" \
  -ex "target remote $GDB_SOCKET" \
  -ex "hbreak main" \
  -ex "continue" \
  -ex 'python import gdb; pc=int(gdb.parse_and_eval("$pc")); target=int(gdb.parse_and_eval("&main")); assert pc == target, f"wrong RIP: {pc:#x} vs {target:#x}"; print("LiseOS M1a: QEMU reached Cerune main")' \
  >"$GDB_LOG" 2>&1 || {
    cat "$GDB_LOG" >&2
    python3 - "$MONITOR_SOCKET" "$BUILD" <<'PYMON' || true
import socket, sys, time
from pathlib import Path
sock, directory = sys.argv[1:]
commands = [f"screendump {directory}/boot-screen.ppm", "info registers", "info status"]
try:
    with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as s:
        s.settimeout(3)
        s.connect(sock)
        try:
            s.recv(65535)
        except TimeoutError:
            pass
        for command in commands:
            s.sendall((command + "\n").encode())
            time.sleep(0.25)
            try:
                result = s.recv(65535).decode("utf-8", "replace")
                if command != "info registers" or len(result) < 20000:
                    print(result)
                Path(directory, "qemu-monitor-dump.log").open("a").write(command+"\n"+result+"\n")
            except TimeoutError:
                pass
except (OSError, TimeoutError) as e:
    print(f"Failed to collect QEMU monitor details: {e}", file=sys.stderr)
PYMON
    cat "$QEMU_LOG" >&2
    echo 'QEMU entry smoke failed; diagnostic files are uploaded as CI artifacts' >&2
    exit 1
  }
grep -F 'LiseOS M1a: QEMU reached Cerune main' "$GDB_LOG" >/dev/null || {
  cat "$GDB_LOG" >&2
  echo "entry observation marker missing" >&2
  exit 1
}
cat "$GDB_LOG"

if $report; then
    python3 - "$SESSION" "$BUILD/liseos.entry.json" <<'PY'
import hashlib
import json
from pathlib import Path
import sys

session = Path(sys.argv[1])
def digest(name):
    with (session / name).open("rb") as source:
        sha = hashlib.sha256()
        for chunk in iter(lambda: source.read(65536), b""):
            sha.update(chunk)
        return sha.hexdigest()

record = {"schema": "liseos-entry-v1", "machine": "x86_64-q35",
          "entry": "main", "reached": True, "elf_sha256": digest("kernel.elf"),
          "iso_sha256": digest("boot.iso")}
with Path(sys.argv[2]).open("x", encoding="ascii") as output:
    print(json.dumps(record, separators=(",", ":")), file=output)
PY
fi
