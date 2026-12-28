FROM alpine:3.25

WORKDIR /app

# Alpine removes replaced package versions from its repository, so a pinned version would break the build.
# hadolint ignore=DL3018
RUN apk add --no-cache curl dns-root-hints drill unbound \
    && rm /etc/unbound/unbound.conf \
    && mkdir -p config/conf.d data \
    && cp /usr/share/dns-root-hints/named.root data/bootstrap.hints \
    && cp /usr/share/dnssec-root/trusted-key.key data/root.key

COPY bootstrap.conf unbound.conf config/
COPY --chmod=755 entrypoint.sh healthcheck.sh ./

LABEL org.label-schema.name="unbound"
LABEL org.label-schema.vendor="kwitsch"
LABEL org.label-schema.vcs-url="https://github.com/kwitsch/docker-unbound"
LABEL org.label-schema.rkt.params="HEALTHCHECK_URL=string name to resolve in the health check (Default: internic.net)"

EXPOSE 53/tcp
EXPOSE 53/udp

ENV HEALTHCHECK_URL="internic.net"

# The entrypoint needs root: it writes /etc/resolv.conf and unbound binds port 53. unbound then drops to the user unbound.
HEALTHCHECK --interval=30s --timeout=30s --start-period=30s --retries=3 CMD ["./healthcheck.sh"]
ENTRYPOINT ["./entrypoint.sh"]
CMD ["unbound"]
