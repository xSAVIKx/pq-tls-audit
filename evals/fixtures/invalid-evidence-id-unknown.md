<!-- expect: EVIDENCE-ID -->
# Post-quantum TLS audit report

- Skill version: 1.1.0
- Date (UTC): 2026-12-05
- Mode: gcp
- Scope: project example-project, hostname app.example.com
- OpenSSL: OpenSSL 3.5.10 (example build)

## Summary

| Hop type | PQ | CLASSICAL | NO-TLS | UNKNOWN | N/A |
| --- | --- | --- | --- | --- | --- |
| client-edge | 1 | 0 | 0 | 0 | 0 |
| edge-backend | 0 | 1 | 0 | 0 | 0 |
| service-service | 0 | 0 | 0 | 2 | 0 |

## Hop 1: client to edge

| Provider | Entry point | Endpoint | TLS policy | Status | Evidence type | Evidence | TLS 1.2 accepted | Certificate | Traps |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| GCP | example-global-lb | app.example.com | no sslPolicy (defaults) | PQ | measured | B: Negotiated TLS1.3 group: X25519MLKEM768 | yes | id-ecPublicKey | CERT-CLASSICAL, TLS12-ACCEPTED |

## Hop 2: edge to backend

| Provider | Entry point | Backend | Backend protocol | Status | Evidence type | Evidence | Traps |
| --- | --- | --- | --- | --- | --- | --- | --- |
| GCP | example-global-lb | example-backend-service | HTTPS | CLASSICAL | docs | D1, D7, D999 | GCP-BACKEND |

## Hop 3: service to service

| Provider | From | To | Status | Evidence type | Evidence | Traps |
| --- | --- | --- | --- | --- | --- | --- |
| GCP | Cloud Run image `example-registry.example.com/app/web:1.0`: service web | outbound HTTPS | UNKNOWN | - | image example-registry.example.com/app/web:1.0; TLS library not read; a handshake record of the workload decides | - |
| GCP | Cloud Run image `example-registry.example.com/app/worker:2.1`: job worker | outbound HTTPS | UNKNOWN | - | image example-registry.example.com/app/worker:2.1; TLS library not read; a handshake record of the workload decides | - |

## What to change

1. [P2] GCP-BACKEND - example-global-lb - Record the risk. No setting gives ML-KEM to this hop.
2. [P3] CERT-CLASSICAL - all endpoints - No change is possible. Public certificate authorities issue no ML-DSA certificate for a website at the check date.
3. [P3] TLS12-ACCEPTED - example-global-lb - Set the minimum TLS version of the SSL policy to TLS 1.3 if no client needs TLS 1.2.

## Not checked

- AWS: not in scope.
- Workload egress: 2 images have the status `UNKNOWN`. A handshake record of each workload decides.
- Each test reached one address of the hostname. If a hostname has more than one address, the other addresses were not tested.
- This skill does not cover: HTTP/3 (QUIC), UDP and QUIC listeners, managed databases and caches, VPN and interconnect links, Cognito domains, App Runner, Global Accelerator, Gateway Load Balancers, VPC Lattice, AppSync, Cloud Run domain mappings, Cloud Run functions URLs, App Engine URLs, Apigee, GCP API Gateway, Media CDN, Cloud Service Mesh, the Azure and Cloudflare services that `azure.md` and `cloudflare.md` do not name, the storage endpoints of S3 and Cloud Storage, and the TLS code of applications other than Cloud Run containers, Lambda functions and the proxies and meshes of `proxies.md` and `kubernetes.md`.
- This report contains account IDs and hostnames. Remove them before you share it.
