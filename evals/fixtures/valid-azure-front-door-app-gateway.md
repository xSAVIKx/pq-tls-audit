# Post-quantum TLS audit report

- Skill version: 1.0.0
- Date (UTC): 2026-12-05
- Mode: azure
- Scope: subscription example-subscription, hostnames www.example.com and gw.example.com
- OpenSSL: OpenSSL 3.5.10 (example build)

## Summary

| Hop type | PQ | CLASSICAL | NO-TLS | UNKNOWN | N/A |
| --- | --- | --- | --- | --- | --- |
| client-edge | 1 | 1 | 0 | 0 | 0 |
| edge-backend | 0 | 0 | 1 | 1 | 0 |
| service-service | 0 | 0 | 0 | 0 | 0 |

## Hop 1: client to edge

| Provider | Entry point | Endpoint | TLS policy | Status | Evidence type | Evidence | TLS 1.2 accepted | Certificate | Traps |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Azure | appgw-example | gw.example.com | AppGwSslPolicy20170401S | CLASSICAL | measured | B: Peer Temp Key: ECDH, prime256v1, 256 bits; TLS 1.2 only | yes | rsaEncryption | AZ-APPGW-NO-TLS13, CERT-CLASSICAL, TLS12-ACCEPTED |
| Azure | fd-example | www.example.com | Standard (serverTlsGroupPolicy absent) | PQ | measured | B: Negotiated TLS1.3 group: X25519MLKEM768 | yes | rsaEncryption | CERT-CLASSICAL, TLS12-ACCEPTED |

## Hop 2: edge to backend

| Provider | Entry point | Backend | Backend protocol | Status | Evidence type | Evidence | Traps |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Azure | appgw-example | settings-example | Http | NO-TLS | config | protocol=Http; D56 | AZ-APPGW-BACKEND-HTTP |
| Azure | fd-example | origin-example.example.net | HttpsOnly | UNKNOWN | - | from docs D54; the pages give no group for the origin connection; a test of the origin shows only what the origin accepts | - |

## Hop 3: service to service

| Provider | From | To | Status | Evidence type | Evidence | Traps |
| --- | --- | --- | --- | --- | --- | --- |

none

## What to change

1. [P1] AZ-APPGW-BACKEND-HTTP - appgw-example - Set the protocol of the HTTP setting `settings-example` to `Https` (D56).
2. [P2] AZ-APPGW-NO-TLS13 - appgw-example - Record the risk. A 2022 predefined policy or a `CustomV2` policy gives TLS 1.3, and the docs do not say that this makes the hop `PQ` (D56).
3. [P3] CERT-CLASSICAL - all endpoints - No change. Public certificate authorities do not issue ML-DSA certificates.
4. [P3] TLS12-ACCEPTED - appgw-example - The endpoint accepts TLS 1.2.
5. [P3] TLS12-ACCEPTED - fd-example - The endpoint accepts TLS 1.2.
6. [P3] no trap - fd-example - Confirm the group of the origin connection. The docs give no test for it (D54).

## Not checked

- GCP, AWS and Cloudflare: not in scope.
- Hop 2 of fd-example: UNKNOWN. No test from the outside decides it.
- Azure: docs only. The author of the skill did not measure it. Each `docs` status needs a test of the endpoint.
- Hop 3: the user named no pair.
- Each test reached one address of the hostname. If a hostname has more than one address, the other addresses were not tested.
- This skill does not cover: HTTP/3 (QUIC), UDP and QUIC listeners, managed databases and caches, VPN and interconnect links, Cognito domains, App Runner, Global Accelerator, Gateway Load Balancers, VPC Lattice, AppSync, Cloud Run domain mappings, Cloud Run functions URLs, App Engine URLs, Apigee, GCP API Gateway, Media CDN, Cloud Service Mesh, the Azure and Cloudflare services that `azure.md` and `cloudflare.md` do not name, the storage endpoints of S3 and Cloud Storage, and the TLS code of applications other than Cloud Run containers, Lambda functions and the proxies and meshes of `proxies.md` and `kubernetes.md`.
- This report contains account IDs and hostnames. Remove them before you share it.
