# Post-quantum TLS audit report

- Skill version: 1.0.0
- Date (UTC): 2026-12-05
- Mode: proxies
- Scope: nginx 1.30.8 on host example-vm, origin origin.example.com, hostname proxy.example.com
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
| nginx | example-nginx | proxy.example.com | default (no ssl_ecdh_curve) | PQ | measured | B: Negotiated TLS1.3 group: X25519MLKEM768 | yes | id-ecPublicKey | CERT-CLASSICAL, TLS12-ACCEPTED |

## Hop 2: edge to backend

| Provider | Entry point | Backend | Backend protocol | Status | Evidence type | Evidence | Traps |
| --- | --- | --- | --- | --- | --- | --- | --- |
| nginx | example-nginx | origin.example.com:443 | HTTPS, proxy_ssl_conf_command Groups X25519MLKEM768:X25519 | CLASSICAL | measured | log: origin trace: HelloRetryRequest selected_group=x25519, then ServerHello key_share=x25519; the origin does not support X25519MLKEM768 (D80, D81) | - |

## Hop 3: service to service

| Provider | From | To | Status | Evidence type | Evidence | Traps |
| --- | --- | --- | --- | --- | --- | --- |

none

## What to change

1. [P1] no trap - example-nginx - Enable X25519MLKEM768 on the origin, for example with a TLS library of OpenSSL 3.5 or later, and test the origin with test A and test B, because the upstream settings of the proxy do not change the result (D81).
2. [P3] CERT-CLASSICAL - all endpoints - No change is possible. Public certificate authorities issue no ML-DSA certificate for a website at the check date.
3. [P3] TLS12-ACCEPTED - example-nginx - Set `ssl_protocols TLSv1.3;` if no client needs TLS 1.2.

## Not checked

- GCP, AWS, Azure and Cloudflare: not in scope.
- Each test reached one address of the hostname. If a hostname has more than one address, the other addresses were not tested.
- This skill does not cover: HTTP/3 (QUIC), UDP and QUIC listeners, managed databases and caches, VPN and interconnect links, Cognito domains, App Runner, Global Accelerator, Gateway Load Balancers, VPC Lattice, AppSync, Cloud Run domain mappings, Cloud Run functions URLs, App Engine URLs, Apigee, GCP API Gateway, Media CDN, Cloud Service Mesh, the Azure and Cloudflare services that `azure.md` and `cloudflare.md` do not name, the storage endpoints of S3 and Cloud Storage, and the TLS code of applications other than Cloud Run containers, Lambda functions and the proxies and meshes of `proxies.md` and `kubernetes.md`.
- This report contains account IDs and hostnames. Remove them before you share it.
