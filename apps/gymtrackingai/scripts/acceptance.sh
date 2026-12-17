#!/usr/bin/env bash
# Requires the outputs of MIC verify and SPA build, Java 21, GnuPG, Docker, Python and Chromium.
set -euo pipefail
umask 077
scripts=$(cd -- "$(dirname -- "$0")" && pwd)
root=$(cd "$scripts/../../../.." && pwd)
cd "$root/mic-gymtrackingai"
unset DEEPSEEK_API_KEY OPENAI_API_KEY SMTP_USERNAME SMTP_PASSWORD
work=$(mktemp -d)
restore_pg='' pg='' mail='' pid='' vite=''
stop_api(){ if [[ -n $pid ]]; then kill "$pid" || true; wait "$pid" || true; pid=''; fi; }
cleanup(){
  stop_api
  if [[ -n $vite ]]; then kill "$vite" || true; fi
  if [[ -n $pg ]]; then docker stop "$pg" >/dev/null; fi
  if [[ -n $restore_pg ]]; then docker stop "$restore_pg" >/dev/null; fi
  if [[ -n $mail ]]; then docker stop "$mail" >/dev/null; fi
  rm -rf -- "${work:?}"
}
trap cleanup EXIT
export DB_USER=postgres SPRING_PROFILES_ACTIVE=dev SMTP_HOST=127.0.0.1 SMTP_PORT=11025 SMTP_FROM=gym@test.invalid SMTP_AUTH=false SMTP_STARTTLS=false
DB_PASSWORD=$(openssl rand -hex 18)
OUTBOX_ENCRYPTION_KEY=$(openssl rand -base64 32)
export DB_PASSWORD OUTBOX_ENCRYPTION_KEY
image=postgres:17.7-alpine@sha256:bb377b7239d2774ac8cc76f481596ce96c5a6b5e9d141f6d0a0ee371a6e7c0f2
pg=$(docker run -d --rm -p 127.0.0.1::5432 -e POSTGRES_PASSWORD="$DB_PASSWORD" "$image")
mail=$(docker run -d --rm -p 127.0.0.1:11025:1025 -p 127.0.0.1:18025:8025 axllent/mailpit:v1.27.10@sha256:b1f1be18af530d939a11ee8820b379e0c88eeec204d904bfad68862adced3a5a)
export BOOTSTRAP_PASSWORD_FILE="$work/password" BOOTSTRAP_EMAIL_FILE="$work/email"
openssl rand -hex 18 > "$BOOTSTRAP_PASSWORD_FILE"
echo operator@test.invalid > "$BOOTSTRAP_EMAIL_FILE"
DB_URL=jdbc:postgresql://$(docker port "$pg" 5432/tcp)/postgres
export DB_URL
query(){ docker exec "$pg" psql -U postgres -Atq -v ON_ERROR_STOP=1 -c "$1"; }
cp_test=$(python3 -c 'import xml.etree.ElementTree as ET; print(ET.parse("target/surefire-reports/TEST-com.gymtrackingai.IdentityTest.xml").find(".//property[@name=\"java.class.path\"]").get("value"))')
start_api(){
 java -Xmx384m -cp "$cp_test" com.gymtrackingai.DeliveryFixture >"$work/api.log" 2>&1 &
 pid=$!
 touch "$work/api.log"
 for _ in {1..90};do
   if grep -q 'Started DeliveryFixture' "$work/api.log";then return;fi
   kill -0 "$pid";sleep 1
 done
 exit 1
}
java -Xmx384m -jar target/mic-gymtrackingai-0.2.0.jar --gym.bootstrap=true --spring.main.web-application-type=none --gym.jobs-enabled=false >"$work/boot.log" 2>&1
start_api
echo "ADMIN and fixture ready"
cd "$root/spa-gymtrackingai"
API_TARGET=http://127.0.0.1:18088 node_modules/.bin/vite preview --host 127.0.0.1 --port 13000 --strictPort >"$work/vite.log" 2>&1 &
vite=$!
sleep 2
kill -0 "$vite"
export E2E_BASE_URL=http://127.0.0.1:13000
node_modules/.bin/playwright test delivery --project=desktop --workers=1 --fail-on-flaky-tests
stop_api
query "INSERT INTO close_schedule SELECT id,current_date-2,'UTC',now()-interval '1 day' FROM users WHERE email<>'operator@test.invalid' ON CONFLICT(user_id) DO UPDATE SET next_day=current_date-2,due_at=now()-interval '1 day'"
start_api
for _ in {1..20};do
  if [[ $(query "select count(distinct state) from daily_summaries where user_id in (select id from users where email<>'operator@test.invalid') and (state='UNPLANNED_REST' or (state='NO_DATA' and score is null))") == 2 ]]; then break;fi
  sleep 1
done
query "select day,d.state,score from daily_summaries d join users on d.user_id=users.id where email<>'operator@test.invalid'"
[[ $(query "select count(distinct d.state) from daily_summaries d join users on d.user_id=users.id where email<>'operator@test.invalid' and (d.state='UNPLANNED_REST' or (d.state='NO_DATA' and score is null))") == 2 ]]
[[ $(query "select count(*) from workout_sessions where state='COMPLETED'") == 1 ]]
stop_api
export PG_CONTAINER="$pg" PGUSER=postgres PGDATABASE=postgres GNUPGHOME="$work/keys"
mkdir -m 700 "$GNUPGHOME"
gpg --batch --passphrase '' --quick-generate-key fixture@test.invalid rsa2048 encr 1d
BACKUP_ENCRYPTION_RECIPIENT=$(gpg --list-keys --with-colons | awk -F: '$1=="fpr"{print $10;exit}')
export BACKUP_ENCRYPTION_RECIPIENT
start=$SECONDS
"$scripts/recovery.sh" backup "$work/db.gpg"
query "INSERT INTO suppressions SELECT id,now() FROM users WHERE email='operator@test.invalid'"
"$scripts/recovery.sh" registry "$work/latest.gpg"
restore_pg=$(docker run -d --rm --network none -e POSTGRES_DB=gym_restore_test -e POSTGRES_PASSWORD="$DB_PASSWORD" "$image")
for _ in {1..30}; do
  if docker exec "$restore_pg" pg_isready -h 127.0.0.1 -U postgres -d gym_restore_test >/dev/null; then break; fi
  sleep 1
done
export PG_CONTAINER="$restore_pg" PGDATABASE=gym_restore_test ISOLATED_TARGET="$restore_pg/gym_restore_test"
"$scripts/recovery.sh" restore "$work/db.gpg" "$work/latest.gpg"
check(){ docker exec "$restore_pg" psql -U postgres -d gym_restore_test -Atq -v ON_ERROR_STOP=1 -c "$1"; }
[[ $(check "SELECT count(*) FROM users WHERE email='operator@test.invalid'") == 0 ]]
[[ $(check "SELECT count(*) FROM workout_sessions WHERE state='COMPLETED'") == 1 ]]
[[ $(check "SELECT count(*) FROM ai_content WHERE answer IS NOT NULL") == 1 ]]
[[ $(check "SELECT count(*) FROM spring_session") == 0 ]]
[[ $(check "SELECT count(*) FROM export_jobs") == 0 ]]
[[ $(check "SELECT count(*) FROM flyway_schema_history WHERE success AND version::integer BETWEEN 1 AND 11") == 11 ]]
[[ $(check "SELECT count(*) FROM ai_content c JOIN workout_sessions w ON w.id=c.workout AND c.user_id=w.user_id WHERE w.state='COMPLETED' AND c.answer IS NOT NULL") == 1 ]]
echo "Isolated recovery verified in $((SECONDS-start)) seconds including backup"
