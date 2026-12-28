#!/usr/bin/env bats

setup() {
  # shellcheck source-path=SCRIPTDIR source=helpers.bash
  source "$BATS_TEST_DIRNAME/helpers.bash"
  setup_root
  data=$root/app/data
  conf=$root/etc/unbound/unbound.conf
  # shellcheck disable=SC2016 # expanded by the stubs
  {
    # records the configuration it was started with
    stub unbound 'echo "config $(basename "$(readlink "$root/etc/unbound/unbound.conf")")" >> "$calls"'
    stub curl 'while [ "$1" != -o ]; do shift; done; echo ". 3600000 NS A.ROOT-SERVERS.NET." > "$2"'
  }
  stub unbound-anchor ''
  stub chown ''
  stub killall ''
  stub pidof 'exit 1'
  stub sleep ''
}

start() {
  cd "$root/app" && run sh ./entrypoint.sh "$@"
}

@test "first start: bootstrap, then unbound with its own configuration" {
  start unbound -v
  [ "$status" -eq 0 ]
  [ "$(cat "$data/root.hints")" = ". 3600000 NS A.ROOT-SERVERS.NET." ]
  [ "$(cat "$root/etc/resolv.conf")" = "nameserver 127.0.0.1" ]
  [ "$(grep -v '^curl' "$calls")" = "unbound 
config bootstrap.conf
unbound-anchor -4 -v -a ./data/root.key
chown -R unbound:unbound ./data
killall unbound
pidof unbound
unbound -v
config unbound.conf" ]
}

@test "later start: no bootstrap" {
  echo hints > "$data/root.hints"
  start unbound
  [ "$status" -eq 0 ]
  [ "$(cat "$calls")" = "unbound 
config unbound.conf" ]
  [ ! -e "$root/etc/resolv.conf" ]
}

@test "a failed download falls back to the bundled hints" {
  stub curl 'exit 22'
  start unbound
  [ "$status" -eq 0 ]
  [ "$(cat "$data/root.hints")" = "bundled hints" ]
}

@test "a download that is not a hints file falls back to the bundled hints" {
  # shellcheck disable=SC2016 # expanded by the stub
  stub curl 'while [ "$1" != -o ]; do shift; done; echo "<html>" > "$2"'
  start unbound
  [ "$status" -eq 0 ]
  [ "$(cat "$data/root.hints")" = "bundled hints" ]
}

@test "an empty root.hints of an earlier version is repaired" {
  : > "$data/root.hints"
  start unbound
  [ -s "$data/root.hints" ]
}

@test "existing hints and anchor in the volume are kept" {
  echo "own hints" > "$data/bootstrap.hints"
  echo "tracked key" > "$data/root.key"
  start unbound
  [ "$(cat "$data/bootstrap.hints")" = "own hints" ]
  [ "$(cat "$data/root.key")" = "tracked key" ]
}

@test "an empty volume gets the bundled anchor" {
  start unbound
  [ "$(cat "$data/root.key")" = "bundled key" ]
}

@test "an interrupted bootstrap runs again" {
  # shellcheck disable=SC2016 # expanded by the stub
  stub unbound-anchor 'kill -9 $PPID'
  start unbound
  [ "$status" -ne 0 ]
  [ ! -e "$data/root.hints" ]
  [ "$(basename "$(readlink "$conf")")" = bootstrap.conf ]

  stub unbound-anchor ''
  start unbound
  [ "$status" -eq 0 ]
  [ "$(tail -n 1 "$calls")" = "config unbound.conf" ]
}

@test "a replaced anchor is no failure" {
  stub unbound-anchor 'exit 1'
  start unbound
  [ "$status" -eq 0 ]
}

@test "waits until the bootstrap unbound has released its port" {
  # shellcheck disable=SC2016 # expanded by the stub
  stub pidof '[ "$(grep -c "^pidof" "$calls")" -lt 3 ]'
  start unbound
  [ "$status" -eq 0 ]
  [ "$(grep -c '^sleep' "$calls")" -eq 2 ]
}

@test "fails when the bootstrap unbound does not stop" {
  stub pidof ''
  start unbound
  [ "$status" -ne 0 ]
  [ "$(grep -c '^config unbound.conf' "$calls")" -eq 0 ]
}

@test "any other command does nothing" {
  start sh -c 'echo ran'
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  [ ! -s "$calls" ]
}
