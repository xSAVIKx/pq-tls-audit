# Post-quantum TLS audit report

- Skill version: 1.0.0
- Date (UTC): 2026-12-05
- Mode: aws
- Scope: account example-account, Region eu-west-1, hostnames www.example.com and origin.example.com
- OpenSSL: OpenSSL 3.5.10 (example build)

## Summary

| Hop type | PQ | CLASSICAL | NO-TLS | UNKNOWN | N/A |
| --- | --- | --- | --- | --- | --- |
| client-edge | 1 | 1 | 0 | 0 | 0 |
| edge-backend | 0 | 2 | 0 | 0 | 0 |
| service-service | 0 | 0 | 0 | 0 | 0 |

## Hop 1: client to edge

| Provider | Entry point | Endpoint | TLS policy | Status | Evidence type | Evidence | TLS 1.2 accepted | Certificate | Traps |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| AWS | example-origin-alb | origin.example.com | ELBSecurityPolicy-2016-08 | CLASSICAL | measured | C: Protocol: TLSv1.2; tests A and B did not complete | yes | id-ecPublicKey | AWS-DEFAULT-2016-08, CERT-CLASSICAL, TLS12-ACCEPTED |
| third party | www.example.com | www.example.com | not read | PQ | measured | B: Negotiated TLS1.3 group: X25519MLKEM768; the endpoint belongs to a CDN that is not in the audited account | yes | id-ecPublicKey | CERT-CLASSICAL, EDGE-NOT-YOURS, TLS12-ACCEPTED |

## Hop 2: edge to backend

| Provider | Entry point | Backend | Backend protocol | Status | Evidence type | Evidence | Traps |
| --- | --- | --- | --- | --- | --- | --- | --- |
| AWS | example-origin-alb | example-targets | HTTPS | CLASSICAL | docs | D2, D8; no listener has a `-PQ-` policy | - |
| third party | www.example.com | example-origin-alb | HTTPS | CLASSICAL | measured | C: Protocol: TLSv1.2; test of the origin endpoint origin.example.com; the origin endpoint is `CLASSICAL`, so this hop is `CLASSICAL` | EDGE-NOT-YOURS |

## Hop 3: service to service

| Provider | From | To | Status | Evidence type | Evidence | Traps |
| --- | --- | --- | --- | --- | --- | --- |

none

## What to change

1. [P1] AWS-DEFAULT-2016-08 - example-origin-alb - Set the policy of the `HTTPS` listener to `ELBSecurityPolicy-TLS13-1-2-Res-PQ-2025-09`. The policy `ELBSecurityPolicy-2016-08` has no TLS 1.3.
2. [P1] EDGE-NOT-YOURS - www.example.com - Change the listener policy of the origin `example-origin-alb` (line 1). Then ask the operator of the CDN if its origin connection offers an ML-KEM group.
3. [P3] CERT-CLASSICAL - all endpoints - No change is possible. Public certificate authorities issue no ML-DSA certificate for a website at the check date.
4. [P3] TLS12-ACCEPTED - example-origin-alb - Select a policy with `TLS13-1-3` in its name if no client needs TLS 1.2.
5. [P3] TLS12-ACCEPTED - www.example.com - The endpoint accepts TLS 1.2. The operator of the CDN controls this setting.

## Not checked

- GCP: not in scope.
- Region eu-west-1 only. The other Regions were not scanned.
- The CDN of www.example.com is not in the audited account. Its settings were not read.
- Each test reached one address of the hostname. If a hostname has more than one address, the other addresses were not tested.
- This skill does not cover: HTTP/3 (QUIC), UDP and QUIC listeners, managed databases and caches, VPN and interconnect links, Cognito domains, App Runner, Global Accelerator, Gateway Load Balancers, VPC Lattice, AppSync, Cloud Run domain mappings, Cloud Run functions URLs, App Engine URLs, Apigee, GCP API Gateway, Media CDN, Cloud Service Mesh, the Azure and Cloudflare services that `azure.md` and `cloudflare.md` do not name, the storage endpoints of S3 and Cloud Storage, and the TLS code of applications other than Cloud Run containers, Lambda functions and the proxies and meshes of `proxies.md` and `kubernetes.md`.
- This report contains account IDs and hostnames. Remove them before you share it.
