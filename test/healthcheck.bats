#!/usr/bin/env bats

setup() {
  # shellcheck source-path=SCRIPTDIR source=helpers.bash
  source "$BATS_TEST_DIRNAME/helpers.bash"
  setup_root
  export HEALTHCHECK_URL=internic.net
  stub unbound-checkconf 'echo 5353'
}

check() {
  cd "$root/app" && run sh ./healthcheck.sh
}

@test "healthy when the name resolves, on the configured port" {
  stub drill 'echo ";; ->>HEADER<<- opcode: QUERY, rcode: NOERROR, id: 1"'
  check
  [ "$status" -eq 0 ]
  grep -qx 'drill -p 5353 internic.net @127.0.0.1' "$calls"
}

@test "healthy when the name does not exist" {
  stub drill 'echo ";; ->>HEADER<<- opcode: QUERY, rcode: NXDOMAIN, id: 1"'
  check
  [ "$status" -eq 0 ]
}

@test "unhealthy on SERVFAIL, although drill exits with 0" {
  stub drill 'echo ";; ->>HEADER<<- opcode: QUERY, rcode: SERVFAIL, id: 1"'
  check
  [ "$status" -eq 1 ]
}

@test "unhealthy without a reply" {
  stub drill 'exit 1'
  check
  [ "$status" -eq 1 ]
}
