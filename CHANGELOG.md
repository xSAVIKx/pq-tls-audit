# Changelog

## Unreleased

Optional tool setup and a self-test, and a new reference for reverse proxies.

- Eval kit. `scripts/check-report.sh` checks a report against the format rules
  of `report.md`: the sections and their order, the table columns, the status
  values, the evidence types, the evidence IDs, the trap IDs, the priority
  lines, the summary counts, and the hard rules that a script can check (for
  example: no `PQ` for egress without a measurement, no P1 line for a trap that
  has no P1 priority, one Cloud Run row for each image). It prints one line for
  each violation and exits with 1. `check-report.sh --list-rules` prints the
  rules that it does not check. `evals/fixtures/` has 5 valid and 5 invalid
  reports, and `evals/scenarios.md` has 11 prompt scenarios for a person or a
  later harness. `scripts/check.sh` runs the checker over the fixtures. It needs
  `python3`, and installs nothing.
- `references/azure.md` and `references/cloudflare.md`: two provider references
  built from provider documentation only. The author has no Azure or
  Cloudflare account, so nothing in them is measured. Each file starts with
  the banner "UNVERIFIED". Azure covers Front Door (key exchange policy
  `Standard`, `Enhanced`, `Custom`), Application Gateway v2, API Management,
  App Service, Container Apps and Load Balancer. Cloudflare covers the proxy,
  the origin connection (automatic key exchange and compliance requirements),
  Workers `fetch()`, Tunnel and Spectrum. Each file gives read-only commands
  and status rules with `docs` evidence. Where the docs give no group, the
  status is `UNKNOWN` and the agent must run the OpenSSL tests. Evidence IDs
  D53 to D72 in `evidence.md`, dated 2026-12-05. `SKILL.md` routes to both
  files and permits their read-only commands. `report.md` has a line for
  "docs only" providers.
- `references/proxies.md`: measured post-quantum key exchange results for
  nginx, HAProxy, Caddy, Envoy and Traefik, as a TLS server and as a TLS client
  of an origin, with the settings that change them. `SKILL.md` routes to it when
  the user runs one of these proxies. Evidence IDs D24 to D29 in `evidence.md`,
  measured 2026-12-05 with local containers.
- `scripts/lab/proxies.sh`: rebuilds the proxy lab with docker. The caller runs
  it through the host job pool.
- `references/kubernetes.md`: measured post-quantum key exchange results for
  ingress-nginx, Envoy Gateway, Istio (ingress gateway, sidecar mTLS, ambient
  ztunnel), Traefik as an ingress and Linkerd, in a real kind cluster. It gives
  the setting that enables PQ in each data plane (for Istio,
  `COMPLIANCE_POLICY=pqc`), and read-only `kubectl get` commands for the
  auditor. `SKILL.md` routes to it. Evidence IDs D30 to D42 in `evidence.md`,
  measured 2026-12-05. A default Istio mesh is `CLASSICAL` on every measured hop.
- `scripts/lab/kubernetes.sh`: rebuilds the Kubernetes lab with kind and helm.
- `references/gcp.md`: more Google Cloud load balancer types, measured
  2026-12-05. A table finds the type from `loadBalancingScheme`, `region` and
  the target of a forwarding rule. The regional external and the regional
  internal Application Load Balancer and the global external proxy Network
  Load Balancer are `PQ` on the client hop by default and with `ENABLED`, and
  `CLASSICAL` with `DEFERRED`. The backend hop is `CLASSICAL` (`x25519`) for
  each measured type, and the SSL policy does not change it. The hop to a
  backend bucket stays `UNKNOWN`. A new part "Wait before a second test" gives
  the measured times of a policy change. `SKILL.md` names these types in the
  line of `gcp.md`.
- `references/gcp.md`: a new part "GKE Gateway". The GatewayClass
  `gke-l7-global-external-managed` is a global external Application Load
  Balancer. A `GCPGatewayPolicy` attaches the SSL policy. The read-only
  command `kubectl get gateway,gcpgatewaypolicy -A` needs the permission of
  the user. New trap `GCP-GKE-APPPROTOCOL`.
- `references/aws-elb.md`: the Network Load Balancer is now measured. A `TLS`
  listener has the same policy rules as an `HTTPS` listener. The hop to a
  `TLS` target follows the policy of the listener. A `TCP` listener is end to
  end, so the result is the result of the target. A target that the agent
  cannot reach stays `UNKNOWN`. A new line says that App Runner and Global
  Accelerator are not covered and not measured.
- `references/evidence.md`: IDs D43 to D52. D43 to D46 and D50 to D52 are
  measurements of 2026-12-05. D47 to D49 are provider documentation.
- Corrections of older text that the new data contradicts. No older evidence
  line changed.
  - `aws-elb.md`, rule 8 of the `edge-backend` rules: the note "measured on
    an Application Load Balancer only" was for each Network Load Balancer.
    It is now only for a Network Load Balancer with more than one `TLS`
    listener.
  - `openssl-tests.md`: "A change of a TLS policy can need 2 minutes to
    apply" is now "between 18 seconds and 4 minutes 30 seconds in the
    measurements". A regional SSL policy on GCP needed up to 4 minutes
    30 seconds.
  - D15 gives 81 seconds for a global SSL policy. The new measurement gave
    approximately 30 seconds. D15 stays as it is, and D46 names the two
    values.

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

## 1.4.2 - 2026-12-05

Corrections after an independent review of 1.4.1. The statements D6, D18 and
D21 were checked again on 2026-12-05. The new commands and filters were
tested on sample data only, not on a cloud account.

- `aws-elb.md`: a target that you cannot reach behind a `-PQ-` listener is
  `UNKNOWN`, not `PQ`. An offer of the load balancer does not prove the hop.
  The test of a target that you can reach uses the hybrid groups and test B.
- `aws-elb.md`: a `TCP` or `UDP` listener has the `edge-backend` status
  `N/A`. A `TCP` target group is `NO-TLS` only behind a `TLS` listener. A
  `CNSA2` listener with an `RFC9151` listener is `UNKNOWN`. Classic Load
  Balancers have a `client-edge` rule and a rule for `InstanceProtocol`.
- `gcp.md`: a target TCP proxy and a pass-through load balancer have the
  `edge-backend` status `N/A`. A regional internet NEG validates no
  certificate by default, for the two endpoint types (D18).
- `SKILL.md`, `gcp.md`, `gcp-cloud-run.md`: a project with Cloud Run jobs and
  no services now gets the egress rows. The Cloud Run commands have a `jq`
  filter that leaves out the environment variables.
- `gcp-cloud-run.md`: the HTTP 404 of an internal ingress was measured for
  `internal-and-cloud-load-balancing` only.
- `aws-apigateway.md`: `SecurityPolicy_TLS13_2025_EDGE` accepts TLS 1.3 only,
  so it does not get `TLS12-ACCEPTED`. `get-stage` has its own `--query`
  text. New rules for a VPC link of an HTTP API (D22) and for WebSocket API
  integrations.
- `aws-cloudfront.md`: `list-distributions` has a `--query` text that leaves
  out the custom origin headers. A `NO-TLS` S3 website endpoint cannot use
  `https-only` (D23). A `NO-TLS` VPC origin is P2.
- `openssl-tests.md`: fixed Homebrew paths in place of a command
  substitution, the container form of the tests, a limit for mutual TLS, and
  a note for a provider hostname that is not in the inventory.
- `egress.md`: Docker pulls an image that is not local, and
  `/etc/pki/tls/openssl.cnf` is read when `/etc/ssl/openssl.cnf` is absent.
- `report.md`: "plain HTTP that is open to clients" is no longer in the list
  of things that the skill does not cover, because the provider files give
  `NO-TLS` rows for it. VPC Lattice, AppSync, Cloud Service Mesh and the
  storage endpoints of S3 and Cloud Storage are now in that list.
- `README.md`: a warning about the secrets that read-only credentials can
  read.
- `scripts/check.sh`: checks the `Version:` line of `SKILL.md`, the version
  line of `report.md` and the heading of `CHANGELOG.md`.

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
