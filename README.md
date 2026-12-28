# docker-unbound

[unbound](https://nlnetlabs.nl/projects/unbound/about/) as a container image: a validating, caching DNS server that resolves recursively from the root servers and uses no other resolver.

- Based on Alpine 3.25, with `unbound` and `drill`.
- Validates DNSSEC and keeps the trust anchor of the root zone up to date.
- On the first start it downloads the current root hints from internic.net and verifies the trust anchor.
- Answers over IPv4 for localhost and private networks (`10.0.0.0/8`, `172.16.0.0/12`, `192.168.0.0/16`).

## Usage

```bash
docker run -d --name unbound --restart unless-stopped \
  -p 53:53/udp -p 53:53/tcp \
  kwitsch/unbound
```

```yaml
services:
  unbound:
    image: kwitsch/unbound
    restart: unless-stopped
    ports:
      - "53:53/udp"
      - "53:53/tcp"
    volumes:
      - ./conf.d:/app/config/conf.d:ro # optional
```

The container needs access to port 53 (UDP and TCP) of the internet, and to HTTPS on the first start.

## Tags

| Tag                | Built from                                                                     |
| ------------------ | ------------------------------------------------------------------------------ |
| `v1.2.0`, `latest` | a version tag                                                                  |
| `monthly`          | the newest release `monthly-*`, rebuilt on the first of each month             |
| `dev`              | the branch `main`                                                              |

Platforms: `linux/amd64`, `linux/arm64`, `linux/arm/v7`, `linux/arm/v6`.

## Folders

| Path                 | Content                                                               |
| -------------------- | --------------------------------------------------------------------- |
| `/app/config/conf.d` | your own `*.conf` files, included at the end of the `server:` section |
| `/app/config`        | `unbound.conf` and `bootstrap.conf` (used only during the first start) |
| `/app/data`          | root hints and trust anchor; must be writable                         |

A file in `conf.d` that sets options of other sections starts with the name of the section:

```
server:
    local-data: "nas.example.lan. A 192.168.1.10"

forward-zone:
    name: "example.lan."
    forward-addr: 192.168.1.1
```

`/app/data` can be a volume, it is filled on the first start. To run the first start again, delete `/app/data/root.hints` and restart the container. This also renews an outdated trust anchor.

## Environment

| Variable          | Default        | Meaning                                       |
| ----------------- | -------------- | --------------------------------------------- |
| `HEALTHCHECK_URL` | `internic.net` | domain name that the health check resolves    |

The health check fails when unbound does not reply or replies with an error such as `SERVFAIL`. A name that does not exist (`NXDOMAIN`) counts as healthy.

## Development

```bash
npx --yes bats@1.13.0 test                                     # tests of the scripts
docker build -t unbound . && .github/scripts/smoke-test.sh unbound
```

`AGENTS.md` lists all commands and the rules for changes.

## License

[The Unlicense](LICENSE)
