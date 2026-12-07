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
   load balancer. A forwarding rule whose `target` contains `targetPools/` or
   `targetInstances/` is also a pass-through load balancer (D79).
5. An SSL policy can be in a different project. Describe it with its own
   `--project`.
6. A forwarding rule whose `target` contains `serviceAttachments/` is a
   Private Service Connect endpoint. It matches no line of the table below.

GKE Ingress and GKE Gateway create the same resources, so the lists include
them. "GKE Gateway" below gives the rules for them.

## Load balancer types

Read `loadBalancingScheme`, `region` and `target` of each forwarding rule. A
forwarding rule with no `region` key is global.

| `loadBalancingScheme` | `region` | Target | Load balancer type |
| --- | --- | --- | --- |
| `EXTERNAL_MANAGED` | absent | target HTTPS proxy | Global external Application Load Balancer |
| `EXTERNAL_MANAGED` | present | target HTTPS proxy | Regional external Application Load Balancer |
| `INTERNAL_MANAGED` | present | target HTTPS proxy | Regional internal Application Load Balancer |
| `INTERNAL_MANAGED` | absent | target HTTPS proxy | Cross-region internal Application Load Balancer |
| `EXTERNAL_MANAGED` | absent | target SSL proxy | Global external proxy Network Load Balancer |
| `EXTERNAL` | absent or present | target HTTPS proxy | Classic Application Load Balancer |
| `EXTERNAL` | absent or present | target SSL proxy | Classic proxy Network Load Balancer |
| any | absent or present | target TCP proxy | Proxy Network Load Balancer with no TLS termination. Use rule 5 of the `client-edge` rules. |
| any | absent or present | target HTTP proxy | Application Load Balancer, HTTP frontend. Use rule 6 of the `client-edge` rules. |
| any | absent or present | `backendService`, a target pool or a target instance | Pass-through Network Load Balancer. Use rule 5 of the `client-edge` rules. |

The author measured the lines 1, 2, 3 and 5 (D43, D44). The lines 4, 6 and 7
have `docs` evidence only (D47). The last three lines have no TLS policy of
their own. If a forwarding rule matches no line, write its
`loadBalancingScheme` and its target in "Not checked". Write no row for a
forwarding rule with `IPProtocol` `UDP`, `ESP`, `AH`, `SCTP` or `ICMP`. The
tests use TLS over TCP.

A regional target proxy uses a regional SSL policy. `gcloud compute
ssl-policies list` shows the global policies and the regional policies. Read
`region` of the policy that `sslPolicy` names.

A backend bucket is a backend of an Application Load Balancer. It has no
entry point of its own. A URL map points to it with a `defaultService` or a
`service` value that contains `backendBuckets/`. The `client-edge` hop is the
hop of the load balancer. The SSL policy of the target proxy applies to the
paths of a backend bucket and to the paths of a backend service (D43).

## GKE Gateway

1. A forwarding rule of a GKE Gateway had a name that starts with `gkegw` in
   the measurement (D45). The target proxy, the URL map and the backend
   services had the same prefix.
2. With the permission of the user, run
   `kubectl get gateways.gateway.networking.k8s.io -A -o json`, piped into
   `jq '[.items[] | {namespace:.metadata.namespace,name:.metadata.name,class:.spec.gatewayClassName}]'`.
   Then run `kubectl get gcpgatewaypolicies.networking.gke.io -A -o json`,
   piped into
   `jq '[.items[] | {namespace:.metadata.namespace,name:.metadata.name,sslPolicy:.spec.default.sslPolicy,targetRef:.spec.targetRef.name}]'`.
   Use the full resource names. The short name `gateway` can select the
   Istio resource of the same name, and one command for two resources fails
   if one of the resource types does not exist. Rule 1 of `SKILL.md` permits
   these two commands only with the permission of the user. Do not run a
   `kubectl` command that writes.
3. The GatewayClass `gke-l7-global-external-managed` creates a global
   external Application Load Balancer: a global forwarding rule with
   `EXTERNAL_MANAGED`, a target HTTPS proxy, a URL map and backend services
   with NEG backends (D45). Use the rules of this file for it.
4. A Gateway has no SSL policy by default (D49). A `GCPGatewayPolicy` gives
   the name of an SSL policy in `spec.default.sslPolicy`. The target HTTPS
   proxy then shows that policy in `sslPolicy` (D45). Read the policy with
   `gcloud compute ssl-policies list`. You do not need `kubectl` for the
   status.
5. The other GatewayClasses and GKE Ingress were not measured. Find the type
   of the load balancer in the table above. Add the note "this GKE
   GatewayClass was not measured" to the two hops. GKE Ingress does not use a
   `GCPGatewayPolicy`. It attaches an SSL policy with the field
   `spec.sslPolicy` of a `FrontendConfig` (D79). The target HTTPS proxy
   shows the policy in the two cases.
6. A Gateway also makes backend services that belong to no Service of the
   user. In the measurement their names contained `serve404` and `serve500`
   (D45). Write no row for them.
7. A backend service of a Gateway with `protocol: HTTP` is `NO-TLS` (rule 4
   of the `edge-backend` rules). This is the normal state for a pod that
   serves plain HTTP. Do not add a trap for it, and do not tell the user to
   set `appProtocol: HTTPS`. That change breaks a pod that serves plain
   HTTP.
8. Add the trap `GCP-GKE-APPPROTOCOL` only when one of these is true: the
   user says that the pod serves TLS, or the Service has the Ingress
   annotation `cloud.google.com/app-protocols`. In the measurement, the
   Gateway ignored that annotation and made the backend service with
   `protocol: HTTP`. The Gateway returned HTTP 503 for a pod that served
   TLS. With `appProtocol: HTTPS` on the port of the Service, the backend
   service changed to `protocol: HTTPS` (D45).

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
   `COMPATIBLE`, minimum TLS 1.0, post-quantum key exchange enabled. Each
   measured type negotiated `X25519MLKEM768` in this state (D43, D45).
2. If the policy has `postQuantumKeyExchange` set to `ENABLED` or `DEFAULT`,
   or the field is absent, the load balancer permits `X25519MLKEM768`. The
   JSON output has no `postQuantumKeyExchange` key for a policy that never set
   it.
3. If the policy has `postQuantumKeyExchange: DEFERRED`, the load balancer
   refuses `X25519MLKEM768` until October 2027. Status `CLASSICAL`, evidence
   type `config`. Add the trap `GCP-DEFERRED`. Each measured type refused
   test A and negotiated `X25519` in test B in this state (D43, D45).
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
   `X25519MLKEM768` with TLS 1.3". A regional internal Application Load
   Balancer is such an address. The author measured it from a VM in the
   same VPC network, and the results were the same as for the external
   types (D43).
9. If the result of a test is not the same as the configuration, read "Wait
   before a second test" below.

### Wait before a second test

A change of an SSL policy does not apply immediately. The author measured
one change for each type (D46). These times are not a guarantee.

| Change | Time until the first classical handshake |
| --- | --- |
| Global SSL policy to `DEFERRED` (global Application Load Balancer, global proxy Network Load Balancer) | approximately 30 seconds. An earlier measurement gave 81 seconds (D15). |
| Regional SSL policy to `DEFERRED` (regional external and regional internal Application Load Balancer) | 3 minutes 30 seconds to 4 minutes 30 seconds |
| New `GCPGatewayPolicy` with a `DEFERRED` policy (GKE Gateway) | approximately 2 minutes 30 seconds |

If the user changed a policy a short time before the test, wait 5 minutes
and test again. Write the two results in the report if they are different.

## Rules for the `edge-backend` hop

If the entry point is a target TCP proxy or a pass-through load balancer, the
`edge-backend` hop is `N/A` (rule 5 of the `client-edge` rules). Do not use
the rules below for it. They are for a load balancer that terminates TLS. A
`TCP` backend service behind a target SSL proxy is `NO-TLS` (rule 4).

Use the first rule that matches. Find the type of the backend before you
read `protocol`. Do rule 1 before rule 4.

1. The backend is a serverless NEG (Cloud Run, Cloud Run functions, App
   Engine) or a backend bucket: the hop stays in the Google network. Status
   `UNKNOWN`. Do not add a trap. This hop is not `NO-TLS`. A `PQ` client
   hop says nothing about it.
   - Serverless NEG: the backend service shows `protocol: HTTP`. Do not use
     that value. In the `Evidence` cell, write "no test from the outside
     decides this hop (D15)". Cite D15 only. D44 and D48 are not about a
     serverless NEG.
   - Backend bucket: no handshake between the load balancer and Cloud
     Storage is visible (D44), and the documentation says nothing about this
     hop (D48). In the `Evidence` cell, write "no test from the outside
     decides this hop (D44, D48)".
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
   "measured for a global `INTERNET_FQDN_PORT` endpoint only". For `HTTP2`,
   add the note "measured with `HTTPS` only (D17)".
4. `protocol` is `HTTP`, `TCP` or `H2C`: status `NO-TLS`, evidence type
   `config`. For an instance group or a zonal NEG, add the note "Google
   encrypts this traffic below TLS. The load balancing documentation does not
   say that this encryption is post-quantum."
5. `protocol` is `HTTPS`, `HTTP2` or `SSL`: status `CLASSICAL`, evidence type
   `docs`, evidence `D1, D7, D44`. For `HTTP2`, the evidence is
   `D1, D7, D44, D98`. For `HTTP2` on a load balancer that is not a global
   external Application Load Balancer, add the note "`HTTP2` measured on the
   global external Application Load Balancer only (D98)". Add the trap
   `GCP-BACKEND`. For a backend of a GKE Gateway, the evidence is `D1, D45`.

Rule 5 does not depend on the SSL policy. The SSL policy changes the client
hop only. The regional external and the regional internal Application Load
Balancer offered `x25519`, `secp256r1` and `secp384r1` to the backend with
no policy, with `ENABLED` and with `DEFERRED` (D44). Each measured type
offered these three groups and no ML-KEM group in each ClientHello that the
log kept. The measured types are the two regional types, the global
external Application Load Balancer, the global external proxy Network Load
Balancer with `protocol: SSL`, and the GKE Gateway (D44, D45). Each one
negotiated `x25519`. A
`postQuantumKeyExchange: ENABLED` policy does not make the backend hop `PQ`.
With `protocol: HTTP2`, the global external Application Load Balancer
offered the same three groups and negotiated `x25519` (D98). Only the ALPN
value changed (`h2`). The protocol `HTTP2` was not measured on the other
types.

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
| `GCP-BACKEND` | A GCP backend service uses `HTTPS`, `HTTP2` or `SSL`. No setting gives ML-KEM to this hop. The SSL policy does not change it. Record the risk. | P2 |
| `GCP-GKE-APPPROTOCOL` | A backend service of a GKE Gateway has `protocol: HTTP`, and the pod serves TLS or the Service has the Ingress annotation `cloud.google.com/app-protocols`. The Gateway does not read that annotation. The change is `appProtocol: HTTPS` on the port of the Service. Make it only for a pod that serves TLS. The hop is then TLS, but it is `CLASSICAL`, not `PQ`. | P2 |

## Evidence

This file uses D1, D7, D15, D17, D18, D20, D43 to D49, D79 and D98 of `evidence.md`.
