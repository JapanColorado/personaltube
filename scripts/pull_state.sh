#!/bin/bash
# Work against real data: pull a fresh copy of the server's state (pull_server_backup.sh), then put it where the
# local copy (`pixi run start`) reads it. Changes made locally stay local; the server never sees them.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
bash "$ROOT/scripts/pull_server_backup.sh" "$@"
for f in "$ROOT"/server-backup/state.db "$ROOT"/server-backup/state-*.db; do
    [ -f "$f" ] || continue  # state.db, and state-<lang>.db of each language profile
    cp "$f" "$ROOT/$(basename "$f")"
    rm -f "$ROOT/$(basename "$f")-wal" "$ROOT/$(basename "$f")-shm"
done
echo "Local databases replaced with the server's. Restart a running local copy to be sure it reads them."
