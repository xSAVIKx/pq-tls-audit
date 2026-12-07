# Post-quantum TLS audit report

- Skill version: 1.1.0
- Date (UTC): 2026-12-05
- Mode: cloudflare
- Scope: zone example.com, hostname www.example.com
- OpenSSL: not available

## Summary

| Hop type | PQ | CLASSICAL | NO-TLS | UNKNOWN | N/A |
| --- | --- | --- | --- | --- | --- |
| client-edge | 1 | 0 | 0 | 0 | 0 |
| edge-backend | 0 | 0 | 0 | 1 | 0 |
| service-service | 0 | 0 | 0 | 0 | 0 |

## Hop 1: client to edge

| Provider | Entry point | Endpoint | TLS policy | Status | Evidence type | Evidence | TLS 1.2 accepted | Certificate | Traps |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Cloudflare | www.example.com | www.example.com | tls_1_3=on, ssl=strict | PQ | docs | D63, D72; the client decides | not tested | not tested | - |

## Hop 2: edge to backend

| Provider | Entry point | Backend | Backend protocol | Status | Evidence type | Evidence | Traps |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Cloudflare | www.example.com | origin.example.net | strict | UNKNOWN | - | from docs D64, D73; test A of the origin did not run; test A, then the Logpush field `OriginTLSKeyExchangeGroup` decide (D70); an `http` visitor request goes to the origin over HTTP; default assumed | - |

## Hop 3: service to service

| Provider | From | To | Status | Evidence type | Evidence | Traps |
| --- | --- | --- | --- | --- | --- | --- |

none

## What to change

1. [P3] no trap - www.example.com - Run test A of `openssl-tests.md` against the origin `origin.example.net` with OpenSSL 3.5 or later.

## Not checked

- GCP, AWS and Azure: not in scope.
- Hop 2 of www.example.com: UNKNOWN. Test A of the origin, then the Logpush field `OriginTLSKeyExchangeGroup` decide.
- Cloudflare: docs only. The author of the skill did not measure it. Each `docs` status needs a test of the endpoint.
- OpenSSL 3.5 not available. No `openssl` binary was available, so no test of `openssl-tests.md` ran.
- Configuration rules and Cloudflare Load Balancing not read.
- Automatic key exchange and compliance requirements not read. Default assumed.
- This skill does not cover: HTTP/3 (QUIC), UDP and QUIC listeners, managed databases and caches, VPN and interconnect links, Cognito domains, App Runner, Global Accelerator, Gateway Load Balancers, VPC Lattice, AppSync, Cloud Run domain mappings, Cloud Run functions URLs, App Engine URLs, Apigee, GCP API Gateway, Media CDN, Cloud Service Mesh, the Azure and Cloudflare services that `azure.md` and `cloudflare.md` do not name, the storage endpoints of S3 and Cloud Storage, and the TLS code of applications other than Cloud Run containers, Lambda functions and the proxies and meshes of `proxies.md` and `kubernetes.md`.
- This report contains account IDs and hostnames. Remove them before you share it.
