#!/usr/bin/env bash
# Creates and destroys only its own demo containers. Publishes no host ports.
set -euo pipefail
root=$(mktemp -d)
src=
dst=
cleanup() {
  for cid in "$src" "$dst"; do
    if [ -n "$cid" ]; then docker rm -fv "$cid" >/dev/null || :; fi
  done
  rm -rf "$root"
}
trap cleanup EXIT
db_image=postgres:17
src=$(docker run -d -e POSTGRES_PASSWORD="$(openssl rand -hex 24)" "$db_image")
dst=$(docker run -d -e POSTGRES_PASSWORD="$(openssl rand -hex 24)" "$db_image")
for cid in "$src" "$dst"; do
  for attempt in $(seq 1 45); do
    if docker exec "$cid" pg_isready -h 127.0.0.1 -U postgres >/dev/null; then break; fi
    [ "$attempt" -lt 45 ] || { docker logs "$cid"; exit 1; }
    sleep 1
  done
done
docker exec "$src" psql -v ON_ERROR_STOP=1 -U postgres -c "CREATE TABLE recovery_check (id integer PRIMARY KEY, payload text NOT NULL); INSERT INTO recovery_check VALUES (1, 'restore-ok');" >/dev/null
docker exec "$src" pg_dump -U postgres --format=custom postgres > "$root/backup.dump"
test -s "$root/backup.dump"
start=$SECONDS
docker exec -i "$dst" pg_restore --exit-on-error --single-transaction -U postgres -d postgres < "$root/backup.dump"
actual=$(docker exec "$dst" psql -At -v ON_ERROR_STOP=1 -U postgres -c 'SELECT id || chr(58) || payload FROM recovery_check;')
[ "$actual" = '1:restore-ok' ]
printf 'Restored and verified the demo record in %ss.\n' "$((SECONDS - start))" | tee -a "${GITHUB_STEP_SUMMARY:-/dev/null}"
