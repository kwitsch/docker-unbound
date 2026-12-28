#!/usr/bin/env bash
# Runs an image as it is shipped and checks what it resolves: smoke-test.sh <image>
# Needs dig, and access to the public DNS servers on port 53.
set -euo pipefail

image=$1
port=15353
work=$(mktemp -d)

cleanup() {
  local rc=$?
  if [ "$rc" -ne 0 ]; then docker logs --tail 200 unbound || true; fi
  docker rm -f unbound > /dev/null 2>&1 || true
  # the data belongs to the user of the container
  docker run --rm -v "$work:/work" --entrypoint rm "$image" -rf /work/data || true
  rm -rf "$work"
  exit "$rc"
}
trap cleanup EXIT

fail() {
  echo "::error::$*"
  exit 1
}

# start [docker run options]: starts a new container and waits until its health check passes
start() {
  docker rm -f unbound > /dev/null 2>&1 || true
  docker run -d --name unbound -p "127.0.0.1:$port:53/udp" -p "127.0.0.1:$port:53/tcp" "$@" "$image" > /dev/null
  wait_healthy
}

wait_healthy() {
  local health
  for _ in $(seq 90); do
    health=$(docker inspect --format '{{.State.Health.Status}}' unbound)
    if [ "$health" = healthy ]; then return; fi
    sleep 1
  done
  fail "container is $health"
}

query() {
  dig -p "$port" @127.0.0.1 +tries=2 +time=10 "$@"
}

echo "Configuration files"
docker run --rm --entrypoint unbound-checkconf "$image" config/bootstrap.conf
# the first start creates root.hints
docker run --rm --entrypoint sh "$image" -c \
  'cp data/bootstrap.hints data/root.hints && unbound-checkconf config/unbound.conf'

echo "First start with an empty data directory and an additional configuration"
mkdir "$work/data" "$work/conf.d"
printf 'server:\n    local-data: "drop-in.test. A 192.0.2.1"\n' > "$work/conf.d/local.conf"
start -v "$work/data:/app/data" -v "$work/conf.d:/app/config/conf.d:ro"
logs=$(docker logs unbound 2>&1)
grep -q -- '-- End bootstrap' <<< "$logs" || fail "no bootstrap on the first start"
if grep -q 'download failed' <<< "$logs"; then fail "root.hints was not downloaded"; fi

echo "Resolution over UDP and TCP"
[ -n "$(query +short internic.net A)" ] || fail "no answer over UDP"
[ -n "$(query +short +tcp internic.net A)" ] || fail "no answer over TCP"
[ "$(query +short drop-in.test A)" = 192.0.2.1 ] || fail "conf.d is not included"

echo "DNSSEC validation"
grep -qE '^;; flags:[a-z ]* ad[ ;]' <<< "$(query +dnssec internic.net A)" || fail "answer is not validated"
grep -q 'status: SERVFAIL' <<< "$(query dnssec-failed.org A)" || fail "bogus answer was accepted"
grep -q 'status: NOERROR' <<< "$(query +cd dnssec-failed.org A)" || fail "dnssec-failed.org is not reachable"

echo "The health check fails when the name does not resolve"
if docker exec -e HEALTHCHECK_URL=dnssec-failed.org unbound ./healthcheck.sh > /dev/null; then
  fail "health check ignores SERVFAIL"
fi

echo "unbound does not run as root"
# shellcheck disable=SC2016 # expanded in the container
docker exec unbound sh -c '[ "$(awk "/^Uid:/ { print \$3 }" /proc/1/status)" = "$(id -u unbound)" ]' \
  || fail "unbound does not run as the user unbound"
[ "$(docker exec unbound stat -c %U data/root.key)" = unbound ] || fail "unbound cannot update root.key"

echo "Restart without a second bootstrap"
docker restart -t 10 unbound > /dev/null
wait_healthy
[ "$(docker logs unbound 2>&1 | grep -c -- '-- Start bootstrap')" = 1 ] || fail "bootstrap ran again"

echo "Stop on SIGTERM"
docker stop -t 10 unbound > /dev/null
code=$(docker inspect --format '{{.State.ExitCode}}' unbound)
[ "$code" = 0 ] || fail "exit code $code after SIGTERM"
