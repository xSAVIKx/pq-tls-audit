# Post-quantum TLS audit report

- Skill version: 1.0.0
- Date (UTC): 2026-12-05
- Mode: cloudflare
- Scope: zone example.com, hostname www.example.com
- OpenSSL: OpenSSL 3.5.10 (example build)

## Summary

| Hop type | PQ | CLASSICAL | NO-TLS | UNKNOWN | N/A |
| --- | --- | --- | --- | --- | --- |
| client-edge | 1 | 0 | 0 | 0 | 0 |
| edge-backend | 1 | 0 | 0 | 0 | 0 |
| service-service | 0 | 0 | 0 | 1 | 0 |

## Hop 1: client to edge

| Provider | Entry point | Endpoint | TLS policy | Status | Evidence type | Evidence | TLS 1.2 accepted | Certificate | Traps |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Cloudflare | www.example.com | www.example.com | tls_1_3=on | PQ | measured | B: Negotiated TLS1.3 group: X25519MLKEM768 | yes | id-ecPublicKey | CERT-CLASSICAL, TLS12-ACCEPTED |

## Hop 2: edge to backend

| Provider | Entry point | Backend | Backend protocol | Status | Evidence type | Evidence | Traps |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Cloudflare | www.example.com | origin.example.net | strict | PQ | measured | log: OriginTLSKeyExchangeGroup=X25519MLKEM768; Logpush record that the user gave; an `http` visitor request goes to the origin over HTTP | - |

## Hop 3: service to service

| Provider | From | To | Status | Evidence type | Evidence | Traps |
| --- | --- | --- | --- | --- | --- | --- |
| Cloudflare | Worker api-example | api.example.org | UNKNOWN | - | from docs D64, D67; the destination accepts `X25519MLKEM768` in test A; a handshake record of the destination decides | - |

## What to change

1. [P3] CERT-CLASSICAL - all endpoints - No change. Public certificate authorities do not issue ML-DSA certificates.
2. [P3] TLS12-ACCEPTED - www.example.com - The endpoint accepts TLS 1.2.
3. [P3] no trap - Worker api-example - Confirm the negotiated group in a handshake record of the destination.

## Not checked

- GCP, AWS and Azure: not in scope.
- Hop 3 of Worker api-example: UNKNOWN. A handshake record of the destination decides.
- Cloudflare: docs only. The author of the skill did not measure it. Each `docs` status needs a test of the endpoint.
- Configuration rules and Cloudflare Load Balancing not read.
- Automatic key exchange and compliance requirements not read. Default assumed.
- Each test reached one address of the hostname. If a hostname has more than one address, the other addresses were not tested.
- This skill does not cover: HTTP/3 (QUIC), UDP and QUIC listeners, managed databases and caches, VPN and interconnect links, Cognito domains, App Runner, Global Accelerator, Gateway Load Balancers, VPC Lattice, AppSync, Cloud Run domain mappings, Cloud Run functions URLs, App Engine URLs, Apigee, GCP API Gateway, Media CDN, Cloud Service Mesh, the Azure and Cloudflare services that `azure.md` and `cloudflare.md` do not name, the storage endpoints of S3 and Cloud Storage, and the TLS code of applications other than Cloud Run containers, Lambda functions and the proxies and meshes of `proxies.md` and `kubernetes.md`.
- This report contains account IDs and hostnames. Remove them before you share it.
