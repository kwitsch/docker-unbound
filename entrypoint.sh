#!/bin/sh
# Prepares the root hints and the trust anchor on the first start, then runs unbound.
set -e

# Adds the files that an empty volume mounted at ./data lacks.
seed_data() {
    if [ ! -s ./data/bootstrap.hints ]; then
        cp /usr/share/dns-root-hints/named.root ./data/bootstrap.hints
    fi
    if [ ! -s ./data/root.key ]; then
        cp /usr/share/dnssec-root/trusted-key.key ./data/root.key
    fi
}

# Loads the current root hints. An error page or a partial file must not replace the bundled ones.
get_root_hints() {
    if curl -fsS --max-time 60 -o ./data/root.hints.new https://www.internic.net/domain/named.root \
        && grep -qi 'NS.*root-servers\.net' ./data/root.hints.new; then
        return
    fi
    echo "download failed, using bootstrap.hints"
    cp ./data/bootstrap.hints ./data/root.hints.new
}

# Port 53 must be free before the next unbound starts.
stop_unbound() {
    killall unbound
    for _ in $(seq 100); do
        if ! pidof unbound > /dev/null; then
            return
        fi
        sleep 0.1
    done
    echo "bootstrap unbound did not stop"
    return 1
}

bootstrap() {
    echo "-- Start bootstrap"
    seed_data
    ln -sf /app/config/bootstrap.conf /etc/unbound/unbound.conf
    unbound

    echo "-- Set nameserver"
    echo "nameserver 127.0.0.1" > /etc/resolv.conf

    echo "-- Get root.hints from internic.net"
    get_root_hints

    echo "-- Verify anchor (root.key)"
    # exit code 1 is no failure: the anchor was replaced through the certificate or the builtin anchor
    unbound-anchor -4 -v -a ./data/root.key || echo "root.key was replaced"

    echo "-- Set permissions"
    chown -R unbound:unbound ./data

    stop_unbound
    # last step: root.hints marks a complete bootstrap
    mv ./data/root.hints.new ./data/root.hints
    echo "-- End bootstrap"
}

if [ "$1" = 'unbound' ]; then
    # -s: earlier versions left an empty root.hints when the download failed
    if [ ! -s ./data/root.hints ]; then
        bootstrap
    fi

    echo "-- Start unbound"
    ln -sf /app/config/unbound.conf /etc/unbound/unbound.conf
    exec "$@"
fi
