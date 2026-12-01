#!/bin/bash
# Work against real data: pull a fresh copy of the server's state (pull_server_backup.sh), then put it where the
# local copy (`pixi run start`) reads it. Changes made locally stay local; the server never sees them.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
bash "$ROOT/scripts/pull_server_backup.sh" "$@"
cp "$ROOT/server-backup/state.db" "$ROOT/state.db"
rm -f "$ROOT/state.db-wal" "$ROOT/state.db-shm"
[ -f "$ROOT/server-backup/youtube_meta.jsonl" ] && cp "$ROOT/server-backup/youtube_meta.jsonl" "$ROOT/youtube_meta.jsonl"
echo "Local state.db replaced with the server's. Restart a running local copy to be sure it reads it."
