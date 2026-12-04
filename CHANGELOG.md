# Changelog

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
