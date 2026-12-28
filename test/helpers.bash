# Runs a script of the image in a temporary root with stub commands. Nothing outside $root is written.

setup_root() {
  root=$BATS_TEST_TMPDIR
  repo=$(cd "$BATS_TEST_DIRNAME/.." && pwd)
  calls=$root/calls
  : > "$calls"
  mkdir -p "$root"/{app/config/conf.d,app/data,etc/unbound,usr/share/dns-root-hints,usr/share/dnssec-root,bin}
  cp "$repo"/*.conf "$root/app/config/"
  echo "bundled hints" > "$root/usr/share/dns-root-hints/named.root"
  echo "bundled key" > "$root/usr/share/dnssec-root/trusted-key.key"
  # the scripts use the absolute paths of the image
  local script
  for script in entrypoint.sh healthcheck.sh; do
    sed -E "s#(^|[ \"])/(app|etc|usr)/#\1$root/\2/#g" "$repo/$script" > "$root/app/$script"
  done
  PATH=$root/bin:$PATH
  export root calls
}

# stub <command> <body>: the stub records its call and then runs the body
stub() {
  # shellcheck disable=SC2016 # expanded by the stub
  printf '#!/bin/sh\necho "%s $*" >> "$calls"\n%s\n' "$1" "$2" > "$root/bin/$1"
  chmod +x "$root/bin/$1"
}
