# Post-quantum TLS audit report

- Skill version: 1.4.2
- Date (UTC): 2026-12-05
- Mode: gcp
- Scope: project example-project, namespace example-shop, hostname shop.example.com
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
| Istio | istio-ingressgateway-example | frontend-example | ISTIO_MUTUAL | CLASSICAL | docs | D32; tlsDefaults.ecdhCurves does not change sidecar mTLS (D37) | - |

## Hop 3: service to service

| Provider | From | To | Status | Evidence type | Evidence | Traps |
| --- | --- | --- | --- | --- | --- | --- |
| Istio | sidecar frontend-example | sidecar backend-example | CLASSICAL | docs | D32; release 1.30.9 measured, version of this mesh not read | - |

## What to change

1. [P1] no trap - istio-ingressgateway-example - Set the variable `COMPLIANCE_POLICY=pqc` on `istiod`. A client that does not support ML-KEM cannot connect then (D38).
2. [P2] no trap - sidecar frontend-example - Set the variable `COMPLIANCE_POLICY=pqc` on `istiod` (D37, D38).

## Not checked

- AWS: not in scope.
- The Istio version of the cluster was not read. D32 is a measurement of release 1.30.9.
- This skill does not cover: HTTP/3 (QUIC), managed databases and caches, VPN and interconnect links, Cognito domains, App Runner, Global Accelerator, Gateway Load Balancers, VPC Lattice, AppSync, Cloud Run domain mappings, Cloud Run functions URLs, App Engine URLs, Apigee, GCP API Gateway, Media CDN, Cloud Service Mesh, the Azure and Cloudflare services that `azure.md` and `cloudflare.md` do not name, the storage endpoints of S3 and Cloud Storage, the TLS libraries of workloads other than Cloud Run and Lambda, and TLS pass-through routes.
- This report contains account IDs and hostnames. Remove them before you share it.
