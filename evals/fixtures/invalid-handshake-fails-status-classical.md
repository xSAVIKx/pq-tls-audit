<!-- expect: HANDSHAKE-STATUS -->
# Post-quantum TLS audit report

- Skill version: 1.0.0
- Date (UTC): 2026-12-05
- Mode: kubernetes
- Scope: cluster example-cluster, namespace example-shop, hostname shop.example.com
- OpenSSL: OpenSSL 3.5.10 (example build)

## Summary

| Hop type | PQ | CLASSICAL | NO-TLS | UNKNOWN | N/A |
| --- | --- | --- | --- | --- | --- |
| client-edge | 1 | 0 | 0 | 0 | 0 |
| edge-backend | 0 | 1 | 0 | 0 | 0 |
| service-service | 0 | 0 | 0 | 0 | 0 |

## Hop 1: client to edge

| Provider | Entry point | Endpoint | TLS policy | Status | Evidence type | Evidence | TLS 1.2 accepted | Certificate | Traps |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Envoy Gateway | gw-example | shop.example.com | default (no ClientTrafficPolicy) | PQ | measured | B: Negotiated TLS1.3 group: X25519MLKEM768 | yes | id-ecPublicKey | CERT-CLASSICAL, TLS12-ACCEPTED |

## Hop 2: edge to backend

| Provider | Entry point | Backend | Backend protocol | Status | Evidence type | Evidence | Traps |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Envoy Gateway | gw-example | backend-example:4433 | HTTPS with a BackendTLSPolicy, EnvoyProxy backendTLS.ecdhCurves [X25519MLKEM768] | CLASSICAL | measured | log: origin trace: ClientHello key share X25519MLKEM768 only, origin log no suitable key share, gateway HTTP 503; the handshake fails, traffic does not flow (D88, D89) | HANDSHAKE-FAILS |

## Hop 3: service to service

| Provider | From | To | Status | Evidence type | Evidence | Traps |
| --- | --- | --- | --- | --- | --- | --- |

none

## What to change

1. [P1] HANDSHAKE-FAILS - gw-example - Enable `X25519MLKEM768` on the backend `backend-example` and test it with test A and test B, because the ML-KEM-only list of the gateway does not make a classical backend `PQ` and makes the hop fail (D89).
2. [P3] CERT-CLASSICAL - all endpoints - No change is possible. Public certificate authorities issue no ML-DSA certificate for a website at the check date.
3. [P3] TLS12-ACCEPTED - gw-example - Set `minVersion` to `1.3` in a `ClientTrafficPolicy` if no client needs TLS 1.2.

## Not checked

- GCP, AWS, Azure and Cloudflare: not in scope.
- Each test reached one address of the hostname. If a hostname has more than one address, the other addresses were not tested.
- This skill does not cover: HTTP/3 (QUIC), UDP and QUIC listeners, managed databases and caches, VPN and interconnect links, Cognito domains, App Runner, Global Accelerator, Gateway Load Balancers, VPC Lattice, AppSync, Cloud Run domain mappings, Cloud Run functions URLs, App Engine URLs, Apigee, GCP API Gateway, Media CDN, Cloud Service Mesh, the Azure and Cloudflare services that `azure.md` and `cloudflare.md` do not name, the storage endpoints of S3 and Cloud Storage, and the TLS code of applications other than Cloud Run containers, Lambda functions and the proxies and meshes of `proxies.md` and `kubernetes.md`.
- This report contains account IDs and hostnames. Remove them before you share it.
