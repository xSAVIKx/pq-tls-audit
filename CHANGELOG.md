# Changelog

## Unreleased

Optional tool setup and a self-test, and a new reference for reverse proxies.

- `references/proxies.md`: measured post-quantum key exchange results for
  nginx, HAProxy, Caddy, Envoy and Traefik, as a TLS server and as a TLS client
  of an origin, with the settings that change them. `SKILL.md` routes to it when
  the user runs one of these proxies. Evidence IDs D22 to D27 in `evidence.md`,
  measured 2026-12-05 with local containers.
- `scripts/lab/proxies.sh`: rebuilds the proxy lab with docker. The caller runs
  it through the host job pool.

- `scripts/setup/check-tools.sh`: prints one line for each tool that the skill
  uses. With `--strict` it exits 1 when a required tool is missing.
- `scripts/setup/install-tools.sh`: installs missing tools with apt, apk, dnf or
  Homebrew. It prints the plan first and has `--dry-run`. It uses `sudo` only
  with `--yes`. It does not replace the system OpenSSL. It offers a container
  fallback when the OS package is older than 3.5. It installs `gcloud` and
  `aws` only with `--with-cloud-cli`.
- `scripts/selftest.sh`: checks the parsing rules of `openssl-tests.md`, a local
  `openssl s_server` with and without ML-KEM, and public endpoints.
- `scripts/check.sh`: runs `sh -n` and `shellcheck` on the scripts.

## 1.4.1 - 2026-12-04

Corrections after two full runs of 1.4.0, one on GCP and one on AWS.

- Priorities: P1 is only for a hop that the user can change. A classical hop
  that no setting changes is P2, with the text "Record the risk" and the
  architecture option. `AWS-APIGW-EGRESS` and `AWS-CF-ORIGIN` are now P2.
  `GCP-INTERNET-NEG` is P1 for `HTTP` and P2 for `HTTPS`.
- `egress.md`: a fact from an image or a configuration cannot give the status
  `PQ`. Rule 6 now gives `UNKNOWN` with the fact in the `Evidence` cell.
- `egress.md`: Cloud Run egress always has hop 3 rows, one row for each
  different image.
- `gcp-cloud-run.md`: one hop 1 row for each service, with all its `run.app`
  hostnames. Only the first hostname is tested.
- `SKILL.md`: read the skill files with the file read tool, do not put `|` in
  a `grep` pattern, do not print environment variables. `aws configure list`
  is permitted.
- `openssl-tests.md`: test D uses `grep -e` patterns.
- `aws-cloudfront.md`: `list-distributions` prints nothing for an account
  with no distribution.
- The path of the image of a Cloud Run job.

## 1.4.0 - 2026-12-04

New services, from measurements of 2026-12-04.

- New reference files: `gcp-cloud-run.md` (Cloud Run `run.app` URLs),
  `gcp-cloud-cdn.md` (Cloud CDN cache fill), `aws-lambda.md` (Lambda function
  URLs and the calls that a function makes) and `egress.md` (the outgoing TLS
  of a workload, and how to read the TLS library of an image).
- `aws-apigateway.md`: one row for each entry point, the default `TLS_1_0`
  policy, the limits of HTTP APIs, custom domain names with a `_PQ_` policy,
  and different rules for the outgoing connection of REST APIs and HTTP APIs.
  Four new traps.
- `gcp.md`: a serverless NEG is `UNKNOWN` although its backend service shows
  `protocol: HTTP`. New data for internet NEGs. The load balancer log and the
  custom request headers cannot show the group.
- `openssl-tests.md`: the `New, TLSvX, Cipher is` line gives the version of
  the cipher. Read the negotiated version from `Protocol:` for a handshake
  that completed.
- `report.md`: a `Traps` column for hop 3, a place for notes, and the name of
  the group that completed in test A2.
- `evidence.md`: statements D10 to D21. D6 now says that it is about REST
  APIs.
- Lambda function URLs are no longer in the list of things that the skill
  does not cover.

## 1.3.0 - 2026-12-04

First release as an agent skill.

- `SKILL.md` has the rules, the terms, the steps and the table of reference
  files.
- Reference files: OpenSSL tests, GCP, AWS load balancers, AWS CloudFront, AWS
  API Gateway, evidence statements and the report format.
- Claude Code plugin and marketplace manifests.
