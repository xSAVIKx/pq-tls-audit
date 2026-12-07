<!-- expect: HEADER -->
# Post-quantum TLS audit report

- Skill version: 1.1.0
- Date (UTC): 2026-12-05
- Mode: aws+gcp
- Scope: account example-account, Region eu-west-1, hostname api.example.com
- OpenSSL: OpenSSL 3.5.10 (example build)

## Summary

| Hop type | PQ | CLASSICAL | NO-TLS | UNKNOWN | N/A |
| --- | --- | --- | --- | --- | --- |
| client-edge | 1 | 0 | 0 | 0 | 0 |
| edge-backend | 0 | 0 | 0 | 1 | 0 |
| service-service | 0 | 0 | 0 | 0 | 0 |

## Hop 1: client to edge

| Provider | Entry point | Endpoint | TLS policy | Status | Evidence type | Evidence | TLS 1.2 accepted | Certificate | Traps |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| AWS | example-alb | api.example.com | ELBSecurityPolicy-TLS13-1-2-Res-PQ-2025-09 | PQ | measured | B: Negotiated TLS1.3 group: X25519MLKEM768 | yes | id-ecPublicKey | TLS12-ACCEPTED, CERT-CLASSICAL |

## Hop 2: edge to backend

| Provider | Entry point | Backend | Backend protocol | Status | Evidence type | Evidence | Traps |
| --- | --- | --- | --- | --- | --- | --- | --- |
| AWS | example-alb | example-targets | HTTPS | UNKNOWN | - | SslPolicy=ELBSecurityPolicy-TLS13-1-2-Res-PQ-2025-09; the load balancer offers the hybrid groups (D2, D8); the hop is PQ only if the target accepts TLS 1.3 with one of them; a handshake log of the target decides | - |

## Hop 3: service to service

| Provider | From | To | Status | Evidence type | Evidence | Traps |
| --- | --- | --- | --- | --- | --- | --- |

none

## What to change

1. [P3] CERT-CLASSICAL - all endpoints - No change is possible. Public certificate authorities issue no ML-DSA certificate for a website at the check date.
2. [P3] TLS12-ACCEPTED - example-alb - Select a policy with `TLS13-1-3` in its name if no client needs TLS 1.2.
3. [P3] no trap - example-targets - Confirm the negotiated group in a handshake log of the target.

## Not checked

- GCP: not in scope.
- Region eu-west-1 only. The other Regions were not scanned.
- Hop 2 of example-alb: UNKNOWN. A handshake log of the target decides.
- Each test reached one address of the hostname. If a hostname has more than one address, the other addresses were not tested.
- This skill does not cover: HTTP/3 (QUIC), UDP and QUIC listeners, managed databases and caches, VPN and interconnect links, Cognito domains, App Runner, Global Accelerator, Gateway Load Balancers, VPC Lattice, AppSync, Cloud Run domain mappings, Cloud Run functions URLs, App Engine URLs, Apigee, GCP API Gateway, Media CDN, Cloud Service Mesh, the Azure and Cloudflare services that `azure.md` and `cloudflare.md` do not name, the storage endpoints of S3 and Cloud Storage, and the TLS code of applications other than Cloud Run containers, Lambda functions and the proxies and meshes of `proxies.md` and `kubernetes.md`.
- This report contains account IDs and hostnames. Remove them before you share it.
