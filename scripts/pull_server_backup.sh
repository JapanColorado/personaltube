#!/bin/bash
# Pull a consistent copy of the server's state.db (and the YouTube metadata cache) into server-backup/ here.
#
# The server holds the live data and no backup credentials; the laptop's daily restic job runs this first
# (ExecStartPre in ~/.config/systemd/user/restic-backup@frequent.service.d/), so the copy ends up in the backup.
#
#   scripts/pull_server_backup.sh [ssh-host]     # default: $PT_SERVER, else "rdwhite-vps" (~/.ssh/config)
#
# Restore: stop the container, copy server-backup/state.db to ~/personaltube/data/ on the server, start it again.
set -euo pipefail

HOST="${1:-${PT_SERVER:-rdwhite-vps}}"
REMOTE_DIR="${PT_SERVER_DIR:-personaltube}"
DEST="$(cd "$(dirname "$0")/.." && pwd)/server-backup"
SSH=(ssh -o BatchMode=yes -o ConnectTimeout=15)

# After a resume the network can take a while; the backup job that calls this shouldn't wait for ever.
for attempt in 1 2 3 4 5 6; do
    "${SSH[@]}" "$HOST" true 2>/dev/null && break
    [ "$attempt" -eq 6 ] && { echo "personaltube backup: $HOST unreachable, keeping the previous copy" >&2; exit 1; }
    sleep 20
done

umask 077
mkdir -p "$DEST"
TMP="$(mktemp -d "$DEST/.incoming.XXXXXX")"
trap 'rm -rf "$TMP"' EXIT

# SQLite's online backup, run inside the container: safe while the server is writing.
"${SSH[@]}" "$HOST" "cd $REMOTE_DIR && docker compose exec -T web python -c '
import sqlite3
src = sqlite3.connect(\"/app/data/state.db\")
dst = sqlite3.connect(\"/app/data/backup-snapshot.db\")
src.backup(dst)
dst.close()
'"
scp -q -o BatchMode=yes "$HOST:$REMOTE_DIR/data/backup-snapshot.db" "$TMP/state.db"
"${SSH[@]}" "$HOST" "rm -f $REMOTE_DIR/data/backup-snapshot.db"
# The metadata cache is only appended to and can be fetched again, but that costs API quota.
scp -q -o BatchMode=yes "$HOST:$REMOTE_DIR/data/youtube_meta.jsonl" "$TMP/youtube_meta.jsonl" 2>/dev/null || true

CHECK="$(python3 -c 'import sqlite3, sys; print(sqlite3.connect(sys.argv[1]).execute("pragma integrity_check").fetchone()[0])' "$TMP/state.db")"
[ "$CHECK" = "ok" ] || { echo "personaltube backup: the downloaded database failed its integrity check ($CHECK)" >&2; exit 1; }

mv -f "$TMP/state.db" "$DEST/state.db"
[ -f "$TMP/youtube_meta.jsonl" ] && mv -f "$TMP/youtube_meta.jsonl" "$DEST/youtube_meta.jsonl"
date -Is > "$DEST/pulled-at"
echo "personaltube backup: state.db ($(du -h "$DEST/state.db" | cut -f1)) pulled from $HOST"
