# Post-quantum TLS audit report

- Skill version: 1.1.0
- Date (UTC): 2026-12-05
- Mode: kubernetes
- Scope: cluster example-cluster, namespace example-shop, hostname shop.example.com
- OpenSSL: OpenSSL 3.5.10 (example build)

## Summary

| Hop type | PQ | CLASSICAL | NO-TLS | UNKNOWN | N/A |
| --- | --- | --- | --- | --- | --- |
| client-edge | 0 | 1 | 0 | 0 | 0 |
| edge-backend | 0 | 1 | 0 | 0 | 0 |
| service-service | 0 | 1 | 0 | 0 | 0 |

## Hop 1: client to edge

| Provider | Entry point | Endpoint | TLS policy | Status | Evidence type | Evidence | TLS 1.2 accepted | Certificate | Traps |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Istio | istio-ingressgateway-example | shop.example.com | default (no tlsDefaults) | CLASSICAL | measured | B: Peer Temp Key: X25519, 253 bits | not tested | not tested | - |

## Hop 2: edge to backend

| Provider | Entry point | Backend | Backend protocol | Status | Evidence type | Evidence | Traps |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Istio | istio-ingressgateway-example | frontend-example | ISTIO_MUTUAL | CLASSICAL | docs | D32; image istio/proxyv2:1.30.9-distroless; tlsDefaults.ecdhCurves does not change sidecar mTLS (D37) | - |

## Hop 3: service to service

| Provider | From | To | Status | Evidence type | Evidence | Traps |
| --- | --- | --- | --- | --- | --- | --- |
| Istio | sidecar frontend-example | sidecar backend-example | CLASSICAL | docs | D32; image istio/proxyv2:1.30.9-distroless, default settings | - |

## What to change

1. [P1] no trap - istio-ingressgateway-example - Set `meshConfig.tlsDefaults.ecdhCurves` to `[X25519MLKEM768, X25519]`. The gateway then prefers the hybrid group and keeps the classical clients (D32).
2. [P2] no trap - sidecar frontend-example - Set the variable `COMPLIANCE_POLICY=pqc` on `istiod` for the sidecar mTLS. The policy is experimental, and a peer that does not support `X25519MLKEM768` cannot connect then (D32, D76).

## Not checked

- GCP, AWS, Azure and Cloudflare: not in scope.
- Each test reached one address of the hostname. If a hostname has more than one address, the other addresses were not tested.
- This skill does not cover: HTTP/3 (QUIC), UDP and QUIC listeners, managed databases and caches, VPN and interconnect links, Cognito domains, App Runner, Global Accelerator, Gateway Load Balancers, VPC Lattice, AppSync, Cloud Run domain mappings, Cloud Run functions URLs, App Engine URLs, Apigee, GCP API Gateway, Media CDN, Cloud Service Mesh, the Azure and Cloudflare services that `azure.md` and `cloudflare.md` do not name, the storage endpoints of S3 and Cloud Storage, and the TLS code of applications other than Cloud Run containers, Lambda functions and the proxies and meshes of `proxies.md` and `kubernetes.md`.
- This report contains account IDs and hostnames. Remove them before you share it.
