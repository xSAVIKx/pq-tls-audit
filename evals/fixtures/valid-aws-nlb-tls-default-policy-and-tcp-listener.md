# Post-quantum TLS audit report

- Skill version: 1.1.0
- Date (UTC): 2026-12-05
- Mode: aws
- Scope: account example-account, Region eu-west-1, hostname nlb.example.com
- OpenSSL: OpenSSL 3.5.10 (example build)

## Summary

| Hop type | PQ | CLASSICAL | NO-TLS | UNKNOWN | N/A |
| --- | --- | --- | --- | --- | --- |
| client-edge | 1 | 1 | 0 | 0 | 0 |
| edge-backend | 0 | 1 | 0 | 0 | 1 |
| service-service | 0 | 0 | 0 | 0 | 0 |

## Hop 1: client to edge

| Provider | Entry point | Endpoint | TLS policy | Status | Evidence type | Evidence | TLS 1.2 accepted | Certificate | Traps |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| AWS | example-nlb-tcp:8443 | nlb.example.com:8443 | none (TCP listener, the target terminates TLS) | PQ | measured | B: Negotiated TLS1.3 group: X25519MLKEM768; TCP listener: the target terminates TLS (D52) | not tested | id-ecPublicKey | CERT-CLASSICAL |
| AWS | example-nlb-tls:443 | nlb.example.com:443 | ELBSecurityPolicy-2016-08 | CLASSICAL | measured | C: Protocol: TLSv1.2; tests A and B did not complete (D50) | yes | id-ecPublicKey | AWS-DEFAULT-2016-08, CERT-CLASSICAL, TLS12-ACCEPTED |

## Hop 2: edge to backend

| Provider | Entry point | Backend | Backend protocol | Status | Evidence type | Evidence | Traps |
| --- | --- | --- | --- | --- | --- | --- | --- |
| AWS | example-nlb-tcp:8443 | example-tcp-targets | TCP | N/A | - | TCP listener: the target terminates TLS, so the load balancer has no TLS hop to the target | - |
| AWS | example-nlb-tls:443 | example-tls-targets | TLS | CLASSICAL | docs | D3, D51; no listener has a `-PQ-` policy | - |

## Hop 3: service to service

| Provider | From | To | Status | Evidence type | Evidence | Traps |
| --- | --- | --- | --- | --- | --- | --- |

none

## What to change

1. [P1] AWS-DEFAULT-2016-08 - example-nlb-tls:443 - Set the policy of the `TLS` listener to `ELBSecurityPolicy-TLS13-1-2-Res-PQ-2025-09`. The policy `ELBSecurityPolicy-2016-08` has no TLS 1.3 (D50).
2. [P3] CERT-CLASSICAL - all endpoints - No change is possible. Public certificate authorities issue no ML-DSA certificate for a website at the check date.
3. [P3] TLS12-ACCEPTED - example-nlb-tls:443 - Select a policy with `TLS13-1-3` in its name if no client needs TLS 1.2.

## Not checked

- GCP: not in scope.
- Region eu-west-1 only. The other Regions were not scanned.
- Each test reached one address of the hostname. If a hostname has more than one address, the other addresses were not tested.
- This skill does not cover: HTTP/3 (QUIC), UDP and QUIC listeners, managed databases and caches, VPN and interconnect links, Cognito domains, App Runner, Global Accelerator, Gateway Load Balancers, VPC Lattice, AppSync, Cloud Run domain mappings, Cloud Run functions URLs, App Engine URLs, Apigee, GCP API Gateway, Media CDN, Cloud Service Mesh, the Azure and Cloudflare services that `azure.md` and `cloudflare.md` do not name, the storage endpoints of S3 and Cloud Storage, and the TLS code of applications other than Cloud Run containers, Lambda functions and the proxies and meshes of `proxies.md` and `kubernetes.md`.
- This report contains account IDs and hostnames. Remove them before you share it.
