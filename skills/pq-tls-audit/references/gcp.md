# GCP

Load when: `gcloud auth list --quiet` and `gcloud config list --quiet` work.

Run each command with `--project=PROJECT_ID --format=json --quiet`. If the
Compute Engine API is not enabled, the project has no load balancers. Write
that in the report.

## Inventory

1. `gcloud compute forwarding-rules list`
2. `gcloud compute target-https-proxies list`
3. `gcloud compute target-ssl-proxies list`
4. `gcloud compute target-tcp-proxies list`
5. `gcloud compute target-http-proxies list`
6. `gcloud compute url-maps list`
7. `gcloud compute ssl-policies list`
8. `gcloud compute backend-services list`
9. `gcloud compute backend-buckets list`
10. `gcloud compute network-endpoint-groups list`
11. `gcloud run services list`

Build one entry point for each forwarding rule.

1. Follow `target` to the target proxy.
2. Follow a target HTTPS proxy to its `sslPolicy` and to its `urlMap`. Read
   the URL map to find the backend services and backend buckets.
3. Follow a target SSL proxy or target TCP proxy to its `service`.
4. A forwarding rule with `backendService` and no `target` is a pass-through
   load balancer.
5. An SSL policy can be in a different project. Describe it with its own
   `--project`.

GKE Ingress and GKE Gateway create the same resources, so the lists include
them. Each Cloud Run service is also an entry point at its `run.app` URL,
unless the service permits internal traffic only or its default URL is
disabled.

## Rules for the `client-edge` hop

Post-quantum key exchange applies to these load balancers: the global external
Application Load Balancer, the classic Application Load Balancer, the regional
external Application Load Balancer, the regional internal Application Load
Balancer, the cross-region internal Application Load Balancer, the global
external proxy Network Load Balancer and the classic proxy Network Load
Balancer.

1. If the target proxy has no `sslPolicy`, the defaults apply: profile
   `COMPATIBLE`, minimum TLS 1.0, post-quantum key exchange enabled.
2. If the policy has `postQuantumKeyExchange` set to `ENABLED` or `DEFAULT`,
   or the field is absent, the load balancer permits `X25519MLKEM768`. The
   JSON output has no `postQuantumKeyExchange` key for a policy that never set
   it.
3. If the policy has `postQuantumKeyExchange: DEFERRED`, the load balancer
   refuses `X25519MLKEM768` until October 2027. Status `CLASSICAL`, evidence
   type `config`. Add the trap `GCP-DEFERRED`.
4. If `minTlsVersion` is not `TLS_1_3`, the endpoint accepts older TLS
   versions. Add the trap `TLS12-ACCEPTED`. Confirm with test C if you can.
5. A target TCP proxy and a pass-through Network Load Balancer do not
   terminate TLS. The backend is the TLS endpoint. Test the hostname with
   `openssl-tests.md`. The `edge-backend` hop is `N/A`.
6. A target HTTP proxy is `NO-TLS`. Do not write a row if its URL map only
   redirects to HTTPS (`defaultUrlRedirect` with `httpsRedirect: true`).
7. For a public endpoint, the result of `openssl-tests.md` decides the status.
8. If you cannot run the tests of `openssl-tests.md`, for example for an internal address that your
   shell cannot reach, use rules 1 to 3. For rules 1 and 2 the status is `PQ`,
   evidence type `config`. Add the note "for clients that offer
   `X25519MLKEM768` with TLS 1.3".

## Rules for the `edge-backend` hop

Use the first rule that matches.

1. The backend is a serverless NEG (Cloud Run, Cloud Run functions, App
   Engine) or a backend bucket: the hop stays in the Google network. Status
   `UNKNOWN`. Do not add a trap.
2. The backend is an internet NEG and the backend service `protocol` is
   `HTTP`: status `NO-TLS`, evidence type `config`. The hop can use the public
   internet. Add the trap `GCP-INTERNET-NEG`.
3. The backend is an internet NEG and `protocol` is `HTTPS` or `HTTP2`: status
   `CLASSICAL`, evidence type `docs`, evidence `D1, D7`. Add the trap
   `GCP-INTERNET-NEG`.
4. `protocol` is `HTTP`, `TCP` or `H2C`: status `NO-TLS`, evidence type
   `config`. For an instance group or a zonal NEG, add the note "Google
   encrypts this traffic below TLS. The load balancing documentation does not
   say that this encryption is post-quantum."
5. `protocol` is `HTTPS`, `HTTP2` or `SSL`: status `CLASSICAL`, evidence type
   `docs`, evidence `D1, D7`. Add the trap `GCP-BACKEND`.

If you can read a handshake log on the backend that shows the negotiated
group, use it in place of rules 3 and 5. The evidence type is then `measured`.

## Traps

| Trap ID | Condition | Priority |
| --- | --- | --- |
| `GCP-INTERNET-NEG` | A GCP backend is an internet NEG. | P1 |
| `GCP-DEFERRED` | An SSL policy has `postQuantumKeyExchange: DEFERRED`. | P1 for a public proxy, P2 for an internal proxy |
| `GCP-BACKEND` | A GCP backend service uses `HTTPS`, `HTTP2` or `SSL`. | P2 |

## Evidence

This file uses D1 and D7 of `evidence.md`.
