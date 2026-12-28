#!/bin/sh
# Healthy: unbound resolves HEALTHCHECK_URL. drill exits with 0 for every reply, so the reply code is checked.
reply=$(drill -p "$(unbound-checkconf -o port)" "$HEALTHCHECK_URL" @127.0.0.1) || exit 1
echo "$reply"
case $reply in
    *"rcode: NOERROR"* | *"rcode: NXDOMAIN"*) exit 0 ;;
esac
exit 1
