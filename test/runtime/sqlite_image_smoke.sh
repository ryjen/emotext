#!/usr/bin/env bash
set -euo pipefail
: "${IMAGE:?provide a local SQLite image}"
work="$(mktemp -d "$RUNNER_TEMP/emotext-sqlite-XXXXXXXX")"
name="emotext-sqlite-$GITHUB_RUN_ID-$GITHUB_RUN_ATTEMPT"
cleanup() {
  docker rm -f "$name" >/dev/null 2>&1 || true
  rm -rf -- "$work"
}
trap cleanup EXIT
mkdir "$work/secrets" "$work/db"
chmod 0755 "$work/secrets"
openssl rand -hex 64 > "$work/secrets/secret_key_base"
openssl rand -hex 64 > "$work/secrets/guardian_secret_key"
chmod 0444 "$work/secrets/"*
# Match the unprivileged deployment UID. Keep all data inside the private temp directory.
opts=(
  --user 1000:1000 --group-add "$(id -g)" --read-only --tmpfs /tmp:rw,nosuid,nodev,size=64m
  --cap-drop ALL --security-opt no-new-privileges
  --mount "type=bind,source=$work/secrets,target=/run/secrets,readonly"
  --mount "type=bind,source=$work/db,target=/app/db"
  --env SQLITE_DATABASE_PATH=/app/db/emotext.db
  --env SECRET_KEY_BASE_FILE=/run/secrets/secret_key_base
  --env GUARDIAN_SECRET_KEY_FILE=/run/secrets/guardian_secret_key
  --env HOME=/tmp --env RELEASE_TMP=/tmp --env PHX_HOST=localhost --env PORT=4000
)
# The runner owns the directory and retains cleanup access.
chmod 0770 "$work/db"
docker run --rm "${opts[@]}" --entrypoint /app/bin/emotext "$IMAGE" eval \
  'Ecto.Adapters.SQLite3 = Emotext.Repo.__adapter__(); Ecto.Migrator.with_repo(Emotext.Repo, fn repo -> Ecto.Migrator.run(repo, Application.app_dir(:emotext, "priv/repo/migrations"), :up, all: true) end)'
test -s "$work/db/emotext.db"
WS_TOKEN="$(docker run --rm "${opts[@]}" --entrypoint /app/bin/emotext "$IMAGE" eval \
  'Ecto.Migrator.with_repo(Emotext.Repo, fn repo -> user = repo.insert!(%Emotext.User{username: "sqlite-smoke", email: "sqlite-smoke@example.invalid", encrypted_password: Bcrypt.hash_pwd_salt("disposable-smoke-only"), gender: :unknown}); {:ok, token, _} = Emotext.Guardian.encode_and_sign(user); IO.puts("WS_JWT=" <> token) end)' \
  | sed -n 's/^WS_JWT=//p' | tail -n 1)"
test -n "$WS_TOKEN"
export WS_TOKEN
for mode in full restart-replay; do
  docker run --detach --name "$name" "${opts[@]}" --env PHX_SERVER=true \
    --publish 127.0.0.1:14000:4000 "$IMAGE"
  for attempt in $(seq 1 45); do
    if curl -fs --max-time 3 http://127.0.0.1:14000/help >/dev/null; then break; fi
    test "$(docker inspect --format '{{.State.Running}}' "$name")" = true
    sleep 2
  done
  curl -fsS --max-time 3 http://127.0.0.1:14000/help >/dev/null
  WS_SMOKE_MODE="$mode" python3 test/runtime/websocket_smoke.py
  docker stop "$name" >/dev/null
  docker rm "$name" >/dev/null
done
unset WS_TOKEN
echo "SQLITE_IMAGE_SMOKE=PASS"
