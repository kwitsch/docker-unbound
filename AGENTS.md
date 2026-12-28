# Repository instructions

## Language

Keep this repository entirely in English: all text, code, identifiers, comments, log messages, documentation, commit messages, branch names, pull request titles and descriptions, issues, and review comments. This applies even when the conversation with the user is in another language.

## Project

The container image `kwitsch/unbound`: unbound on Alpine as a recursive, validating DNS server. `README.md` describes the behavior and every setting.

| Path                 | Content                                                                       |
| -------------------- | ----------------------------------------------------------------------------- |
| `Dockerfile`         | the image; everything lives in `/app`                                         |
| `entrypoint.sh`      | first start (bootstrap) and start of unbound                                  |
| `healthcheck.sh`     | health check of the image                                                     |
| `bootstrap.conf`     | configuration of the temporary unbound that resolves during the bootstrap     |
| `unbound.conf`       | configuration of the server                                                   |
| `test/`              | bats tests of both scripts, with stub commands in a temporary root            |
| `.github/scripts/`   | smoke test of the image, used by CI                                           |

Bootstrap: start unbound with `bootstrap.conf`, make it the only name server of the container, download the root hints, verify the trust anchor, stop it. `data/root.hints` is moved into place last and marks a complete bootstrap.

## Commands

```bash
npx --yes bats@1.13.0 test
shellcheck -x ./*.sh .github/scripts/*.sh test/*.bash test/*.bats
hadolint Dockerfile
actionlint
docker build -t unbound . && .github/scripts/smoke-test.sh unbound
```

## Behavior to preserve

- The public interface: port 53, `HEALTHCHECK_URL`, the paths `/app/config`, `/app/config/conf.d` and `/app/data`, the image tags and platforms. Name a change in the pull request.
- unbound resolves only from the root servers. Do not add a forwarder.
- DNSSEC validation stays on. The image is useless without a current trust anchor: it comes from the package `dnssec-root`, and unbound updates `data/root.key`, so `data` belongs to the user `unbound`.
- The container starts as root, because the entrypoint writes `/etc/resolv.conf` and unbound binds port 53. unbound then drops to the user `unbound` itself. Do not set `USER`.
- A failed download of the root hints falls back to the bundled hints. The server starts anyway.
- The health check must notice a server that replies only with errors. `drill` exits with 0 for every reply.
- `access-control` admits private networks only. An open resolver can be abused for attacks.

## Shell

- The scripts of the image run with the busybox `sh`: POSIX syntax only. Tests and CI scripts use bash.
- Fix a linter finding instead of silencing it. A `disable` names the rule and gives the reason.

## Tests

- Write the test before the logic wherever possible. A bug fix starts with a regression test that fails without the fix.
- The bats tests need no network and no root. `helpers.bash` rewrites the absolute paths of the scripts to a temporary directory; a new path outside `/app`, `/etc` and `/usr` must be added there.
- Configuration, DNSSEC, user, signals and volumes belong in the smoke test. It needs the real root servers, internic.net and dnssec-failed.org, so an outage fails it.

## CI and releases

- `ci.yml` runs on every pull request: linters, bats, smoke test, build for all platforms. It needs no secrets.
- `dev-autobuild.yml` (push to `main`) and `auto_tag_release.yml` (tag `v1.2.3`) run the same checks first and then push to Docker Hub.
- `monthly_autobuild.yml` runs from `main` but builds the source of the newest release `monthly-*`. A change on `main` reaches the tag `monthly` only through a new release of that kind.
- Keep the file names of these workflows: GitHub stores by path whether a workflow is disabled.
- Actions are pinned to a commit with the version as a comment; Dependabot updates them and the base image. The versions of `actionlint`, `hadolint` and `bats` are raised by hand.

## Commits and pull requests

- Do not commit to `main`. Work on a branch and open a pull request.
- Before the pull request, run the change the way a user does and state in the description what was tried and what it showed.
- Do not add a `Co-authored-by:` trailer or a `Generated with` footer.
