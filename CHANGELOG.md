# Changelog

## 1.0.0 - 2026-12-05

The first public release. Its content is internal version 1.4.2 with the
corrections below. They come from a last review before the release. The new
`--query` texts and `jq` filters were tested on sample data only, not on a
cloud account.

- Secrets: `gcloud compute backend-services list`, `gcloud compute url-maps
  list`, `aws apigateway get-resources` and `aws apigatewayv2
  get-integrations` now have a filter that leaves out custom request headers
  and request parameters. The Cloud Run filter reads only the annotations
  that the rules use. Rule 2 of `SKILL.md` tells the agent to filter each
  other `describe` or `get`.
- `gcp-cloud-run.md`: the annotations of a job are in
  `spec.template.metadata.annotations`. The old path gave `null` each time.
- `gcp.md`: a target TCP proxy or a pass-through load balancer that you
  cannot test is `UNKNOWN`, not `PQ`. Forwarding rules for UDP and other
  protocols that are not TCP have no row. A forwarding rule with no target
  proxy and no backend service goes to "Not checked".
- `aws-elb.md`, `evidence.md` (D3): the `CNSA2` policies are for the
  Application Load Balancer only. `UDP`, `QUIC` and `TCP_QUIC` listeners
  have no row. A `TCP_UDP` listener uses the rule of a `TCP` listener. A new
  command gives the address of an instance target.
- `aws-cloudfront.md`: a custom origin with `match-viewer` and a cache
  behavior with `allow-all` is `NO-TLS`. A viewer policy `allow-all` gets a
  P1 line. The `--query` text reads the origin groups. D23 has the statement
  about the protocol to an S3 bucket origin.
- `aws-elb.md`, `evidence.md` (D50, D51, D52, D78): the Network Load
  Balancer is now measured. A `TLS` listener gave the same results as an
  Application Load Balancer for the client hop and for the target hop. A
  `TCP` listener is end to end. These statements have the IDs of the next
  version, so the IDs in `evidence.md` are not continuous.
- `SKILL.md`: an agent that got the skill from a URL gets the reference
  files from the same base URL and the same tag. The agent can write the
  report to a file when the user asks for it.
- `aws-lambda.md`: `AWS-LAMBDA-CRYPTO-POLICY` uses the priorities of
  `egress.md`: P1 for the internet or an unknown destination, P2 in the AWS
  network.
- `aws-apigateway.md`: the detection uses `apigatewayv2 get-domain-names`
  too. The target name of an HTTP API domain name is `ApiGatewayDomainName`.
  An API with no stage has a row with a note.
- macOS: `openssl-tests.md` and the `README.md` name `gtimeout`. The
  allowlist has `date`, and the entries for macOS.
- `README.md` and `report.md`: the "not covered" list names UDP and QUIC
  listeners. It does not name TLS pass-through routes: the skill tests the
  backend through a pass-through load balancer.
- `scripts/check.sh`: the search for evidence IDs uses `grep -owE`. The old
  pattern found no ID with the `grep` of macOS.

## Internal versions before 1.0.0

The versions below were internal. They were not published. They are kept to
show how the skill changed.

### Internal 1.4.2 - 2026-12-05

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

### Internal 1.4.1 - 2026-12-04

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

### Internal 1.4.0 - 2026-12-04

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

### Internal 1.3.0 - 2026-12-04

First release as an agent skill.

- `SKILL.md` has the rules, the terms, the steps and the table of reference
  files.
- Reference files: OpenSSL tests, GCP, AWS load balancers, AWS CloudFront, AWS
  API Gateway, evidence statements and the report format.
- Claude Code plugin and marketplace manifests.
