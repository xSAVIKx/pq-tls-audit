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
6. `gcloud compute url-maps list`, with a pipe into
   `jq 'del(.. | .headerAction?)'`
7. `gcloud compute ssl-policies list`
8. `gcloud compute backend-services list`, with a pipe into
   `jq 'map({name, region, loadBalancingScheme, protocol, enableCDN, groups: [.backends[]?.group]})'`
9. `gcloud compute backend-buckets list`
10. `gcloud compute network-endpoint-groups list`
11. `gcloud compute network-endpoint-groups list-network-endpoints NAME --global`,
    for each global internet NEG. Use `--region=REGION` for a regional one.
12. `gcloud run services list`, with a pipe into `jq length`
13. `gcloud run jobs list`, with a pipe into `jq length`

Commands 12 and 13 print the number of services and jobs only. Do not run
them without the pipe: the full output contains the environment variables of
the containers. `gcp-cloud-run.md` gives the commands that read the fields.

Caution: the full output of commands 6 and 8 can contain custom request
headers (`headerAction`, `customRequestHeaders`). They can hold secrets. Use
the `jq` filters as they are. For a `describe` of an instance, do not print
`metadata`: it can contain a startup script.

Read `networkEndpointType` of each NEG: `SERVERLESS`, `INTERNET_FQDN_PORT`,
`INTERNET_IP_PORT`, or a zonal type. Read `protocol`, `enableCDN` and
`groups` (the `backends[].group` values) of each backend service.

Build one entry point for each forwarding rule.

1. Follow `target` to the target proxy.
2. Follow a target HTTPS proxy to its `sslPolicy` and to its `urlMap`. Read
   the URL map to find the backend services and backend buckets.
3. Follow a target SSL proxy or target TCP proxy to its `service`.
4. A forwarding rule with `backendService` and no `target` is a pass-through
   load balancer.
5. An SSL policy can be in a different project. Describe it with its own
   `--project`.
6. Write no row for a forwarding rule with `IPProtocol` `UDP`, `ESP`, `AH`,
   `SCTP` or `ICMP`. The tests use TLS over TCP.
7. If the `target` is not a target proxy and the rule has no
   `backendService`, for example a Private Service Connect endpoint, write
   no row. Write the forwarding rule in "Not checked".

GKE Ingress and GKE Gateway create the same resources, so the lists include
them.

If command 12 or command 13 returns a number that is not `0`, read
`gcp-cloud-run.md`. Each Cloud Run service is also an entry point at its
`run.app` URL. If a backend service has
`enableCDN: true` or a backend bucket has `enableCdn: true`, read
`gcp-cloud-cdn.md`.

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
   `openssl-tests.md`. The `edge-backend` hop is `N/A`. If you cannot run
   the tests, the status is `UNKNOWN`. Rules 1 to 3 and rule 8 do not apply:
   these load balancers have no SSL policy.
6. A target HTTP proxy is `NO-TLS`. Do not write a row if its URL map only
   redirects to HTTPS (`defaultUrlRedirect` with `httpsRedirect: true`).
7. For a public endpoint, the result of `openssl-tests.md` decides the status.
8. If you cannot run the tests of `openssl-tests.md` for a target HTTPS
   proxy or a target SSL proxy, for example for an internal address that your
   shell cannot reach, use rules 1 to 3. For rules 1 and 2 the status is `PQ`,
   evidence type `config`. Add the note "for clients that offer
   `X25519MLKEM768` with TLS 1.3".

## Rules for the `edge-backend` hop

If the entry point is a target TCP proxy or a pass-through load balancer, the
`edge-backend` hop is `N/A` (rule 5 of the `client-edge` rules). Do not use
the rules below for it. They are for a load balancer that terminates TLS. A
`TCP` backend service behind a target SSL proxy is `NO-TLS` (rule 4).

Use the first rule that matches. Find the type of the backend before you
read `protocol`. Do rule 1 before rule 4.

1. The backend is a serverless NEG (Cloud Run, Cloud Run functions, App
   Engine) or a backend bucket: the hop stays in the Google network. Status
   `UNKNOWN`. Do not add a trap. The backend service of a serverless NEG
   shows `protocol: HTTP` (D15). Do not use that value. This hop is not
   `NO-TLS`.
2. The backend is an internet NEG and the backend service `protocol` is
   `HTTP`: status `NO-TLS`, evidence type `config`. The hop can use the public
   internet. Add the trap `GCP-INTERNET-NEG`.
3. The backend is an internet NEG and `protocol` is `HTTPS` or `HTTP2`: status
   `CLASSICAL`, evidence type `docs`, evidence `D1, D17, D18`. The load
   balancer offers `x25519`, `secp256r1` and `secp384r1` and no ML-KEM group
   to a global `INTERNET_FQDN_PORT` endpoint. It also offers TLS 1.0 to
   TLS 1.3, so the origin decides the version. Add the trap
   `GCP-INTERNET-NEG`. For an `INTERNET_IP_PORT` endpoint, and for each
   endpoint of a regional internet NEG, add the note "the load balancer does
   not validate the certificate of this origin by default (D18)". For a
   regional internet NEG or an `INTERNET_IP_PORT` endpoint, also add the note
   "measured for a global `INTERNET_FQDN_PORT` endpoint only".
4. `protocol` is `HTTP`, `TCP` or `H2C`: status `NO-TLS`, evidence type
   `config`. For an instance group or a zonal NEG, add the note "Google
   encrypts this traffic below TLS. The load balancing documentation does not
   say that this encryption is post-quantum."
5. `protocol` is `HTTPS`, `HTTP2` or `SSL`: status `CLASSICAL`, evidence type
   `docs`, evidence `D1, D7`. Add the trap `GCP-BACKEND`.

If you can read a handshake log on the backend that shows the negotiated
group, use it in place of rules 3 and 5. The evidence type is then `measured`.

The load balancer cannot show the group of the client hop. The request log
has the TLS version and the cipher only. The custom request header variables
`{tls_version}`, `{tls_cipher_suite}`, `{tls_ja3_fingerprint}` and
`{tls_ja4_fingerprint}` do not give the group, and the fingerprints are the
same for a post-quantum handshake and a classical handshake of one client
(D15, D20). Do not use the log or these headers as evidence for `PQ` or for
`CLASSICAL`. Use `openssl-tests.md`.

## Traps

| Trap ID | Condition | Priority |
| --- | --- | --- |
| `GCP-INTERNET-NEG` | A GCP backend is an internet NEG. With `protocol` `HTTP`, the change is to set `HTTPS` or `HTTP2`. With `HTTPS` or `HTTP2`, no setting gives ML-KEM to this hop. Record the risk. The architecture option: move the origin into the Google network. The hop is then no longer on the public internet, but it is not `PQ`. | P1 for `protocol` `HTTP`, P2 for `HTTPS` or `HTTP2` |
| `GCP-DEFERRED` | An SSL policy has `postQuantumKeyExchange: DEFERRED`. | P1 for a public proxy, P2 for an internal proxy |
| `GCP-BACKEND` | A GCP backend service uses `HTTPS`, `HTTP2` or `SSL`. No setting gives ML-KEM to this hop. Record the risk. | P2 |

## Evidence

This file uses D1, D7, D15, D17, D18 and D20 of `evidence.md`.
