#!/bin/sh
# Use PGHOST, PGDATABASE, PGUSER and PGPASSFILE. Keep the MIC stopped during replay.
set -eu
umask 077
[ "$#" = 2 ] || { echo "usage: $0 snapshot|replay FILE" >&2; exit 2; }
file=$2
case "$1" in
snapshot)
  tmp=$(mktemp "$file.XXXXXX")
  trap 'rm -f -- "$tmp"' EXIT
  psql -X -q -v ON_ERROR_STOP=1 -c 'COPY (SELECT user_id,requested_at FROM suppressions ORDER BY user_id) TO STDOUT WITH CSV HEADER' > "$tmp"
  mv -- "$tmp" "$file"
  ;;
replay)
  [ -s "$file" ] && [ "$(head -n 1 "$file")" = user_id,requested_at ] || exit 1
  # Treat the manifest strictly as COPY data, never as SQL or shell input.
  # PostgreSQL dollar quoting must remain literal.
  # shellcheck disable=SC2016
  psql -X -q -v ON_ERROR_STOP=1 --single-transaction \
    -c 'CREATE TEMP TABLE restored_suppressions (LIKE suppressions INCLUDING ALL)' \
    -c '\copy restored_suppressions FROM STDIN WITH CSV HEADER' \
    -c 'INSERT INTO suppressions SELECT * FROM restored_suppressions ON CONFLICT DO NOTHING;
        DELETE FROM export_jobs;
        DELETE FROM spring_session;
        DO $$ DECLARE who uuid; BEGIN
          FOR who IN SELECT user_id FROM suppressions LOOP
            PERFORM apply_suppression(who);
          END LOOP;
          IF EXISTS (SELECT FROM users JOIN suppressions ON id=user_id) THEN
            RAISE EXCEPTION $err$Suppressed accounts remain$err$;
          END IF;
        END $$;' < "$file"
  ;;
*) exit 2 ;;
esac
