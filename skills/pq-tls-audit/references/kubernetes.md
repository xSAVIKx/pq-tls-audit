# Kubernetes: ingress controllers and service meshes

Load when: the user runs ingress-nginx, Envoy Gateway, Istio, Traefik as an
ingress, or Linkerd, and you must decide the TLS status of a hop that the data
plane terminates or starts.

This file is not a provider file. It has no inventory and no traps. It gives
measured results for the default data plane images of five projects, and the
setting that turns the post-quantum key exchange on. Use it to read three
hops: client to ingress (the data plane is the server), ingress to backend pod
(the data plane is the client), and proxy to proxy inside a mesh.
`scripts/lab/kubernetes.sh` rebuilds the lab. A second script,
`scripts/lab/kubernetes-gaps.sh`, rebuilds the measurements of the part "Gaps
(second lab)", which also has the cases of the third lab.

## How to use this file

1. Find the data plane, its image tag and its TLS library. A result is a fact
   only for that image version. Charts and settings change between versions.
2. If you can run the tests of `openssl-tests.md` against the ingress, the
   test result has priority over this file (rule: `measured` over `config`).
3. If you can read the cluster objects but cannot test, use the "Default" and
   "Setting" results below. Evidence type `config`. Write the image tag in the
   `Evidence` cell.
4. For the backend hop and the mesh hops, a handshake record decides. The
   evidence type is then `measured`, and the `Evidence` cell starts with
   `log:` or `capture:` (`report.md`). Without a record, use these two rules:
   - The image version is a version of this file, the settings are the
     default, and the result of this file is `CLASSICAL`: write `CLASSICAL`,
     evidence type `docs`, with the ID of the measurement, for example
     `D32`. Write the image tag in the `Evidence` cell.
   - Each other case: write `UNKNOWN`. Do not write `PQ` from this file
     alone (see `egress.md`, rule 6). If you did not read the image version,
     write "version not read" in the `Evidence` cell.
5. The commands in "What to read in a cluster" are `get` commands. Rule 1 of
   `SKILL.md` permits them only with the permission of the user. Ask before
   you run them. Do not run `kubectl exec`, `port-forward`, `apply`, `edit`
   or `patch`. Do not read the data of a `Secret`.

## What was measured

Method (D36). The lab used a real cluster: kind v0.33.0 (Kubernetes v1.37.0,
one node) on a rootless docker daemon. The charts were installed with helm at
the versions in the table. The origin was `openssl s_server -www -trace
-groups X25519MLKEM768:X25519` in a pod (OpenSSL 3.5.9). The host sent the
tests A, A2, B and C of `openssl-tests.md` through `kubectl port-forward`,
which forwards plain TCP. The origin trace gave the ClientHello and the
ServerHello of the backend hop. For the mesh hops, a pod with `hostNetwork`
ran `tshark` on the node and decoded the hellos. All results below come from
this real cluster. No result comes from a container that only mirrors a data
plane. The ingress controllers had no load balancer. The lab did not measure a
cloud load balancer in front of them.

This first lab did not measure an origin without `X25519MLKEM768`, a Hello
Retry Request, a certificate check by the client, other versions, or more than
one node. The second lab (D86) measured an origin without `X25519MLKEM768`, and
the gaps that the data plane parts below name. The third lab (D93) measured a
Hello Retry Request, TLS 1.2 origins with an RSA certificate, and the
`Backend` resource. Each case of the second lab and of the third lab ran
once. These labs did not measure other versions or more than one node.

## Results

The columns give the negotiated group, or the offered key shares. "PQ" means
`X25519MLKEM768`. "Setting" is the config in the section of the data plane.

| Data plane | Library | Client to ingress, default | Ingress to backend, default | With setting |
| --- | --- | --- | --- | --- |
| ingress-nginx 1.15.1 (nginx 1.27.1) | OpenSSL 3.5.5 | PQ | key shares PQ and x25519; negotiated PQ | same as default. Setting: ConfigMap keys |
| Envoy Gateway 1.10.0 (Envoy 1.40.2) | BoringSSL | PQ | key shares PQ and x25519; negotiated PQ | same as default. Setting: policy objects |
| Istio 1.30.9 ingress gateway (Envoy 1.38.10-dev) | BoringSSL | `CLASSICAL` (x25519) | `CLASSICAL` (x25519) | PQ with `tlsDefaults` or `COMPLIANCE_POLICY=pqc` |
| Istio 1.30.9 sidecar to sidecar | BoringSSL | not applicable | `CLASSICAL` (x25519, TLS 1.3) | PQ with `COMPLIANCE_POLICY=pqc` on istiod only |
| Istio 1.30.9 ambient, ztunnel to ztunnel | rustls, aws-lc | server accepts PQ | key share x25519 only; negotiated x25519 | PQ with `COMPLIANCE_POLICY=pqc` on ztunnel |
| Traefik 3.8.0 as ingress | Go 1.27.4 | PQ | key shares PQ and x25519; negotiated PQ | same as the container (D27) |
| Linkerd edge-26.12.1 (proxy 2.375.0) | rustls, aws-lc-rs | server accepts PQ | key shares PQ and x25519; negotiated PQ | no setting needed |

The image digests are in D30 to D35.

## ingress-nginx (D30)

Chart `ingress-nginx` 4.15.1, controller image `registry.k8s.io/ingress-nginx/controller:v1.15.1`.
nginx 1.27.1 was built with OpenSSL 3.5.5, and the image ships OpenSSL 3.5.5.
The Kubernetes project archived the repository `kubernetes/ingress-nginx` on
2026-03-23 (D41). The chart still installs. Report that no fix for a future
TLS defect is promised.

1. Client to ingress, default: the generated `nginx.conf` has `ssl_ecdh_curve
   auto;`. Tests A and B completed with `X25519MLKEM768`. Test A2 did not
   complete. Test C completed with TLS 1.2 and `X25519`.
2. Ingress to backend, default: with the annotation
   `nginx.ingress.kubernetes.io/backend-protocol: "HTTPS"`, the ClientHello
   offered `X25519MLKEM768`, `x25519`, `secp256r1`, `x448`, `secp384r1`,
   `secp521r1`, `ffdhe2048` and `ffdhe3072`, with the key shares
   `X25519MLKEM768` and `x25519`. The origin selected `X25519MLKEM768`.
3. Setting, in the controller ConfigMap (`ingress-nginx-controller`):
   `ssl-ecdh-curve: "X25519MLKEM768:X25519"` for the server side, and
   `http-snippet: "proxy_ssl_conf_command Groups X25519MLKEM768:X25519;"` for
   the backend side. The results equal the default, but the backend
   ClientHello then offered `X25519MLKEM768` and `x25519` with one key share.
4. With `X25519` in both keys, test A did not complete, and the backend hop
   negotiated `x25519`. The keys work.
5. The `http-snippet` key is a ConfigMap key. The lab did not test the
   annotations `server-snippet` and `configuration-snippet`.

## Envoy Gateway (D31)

Chart `gateway-helm` 1.10.0. The data plane image is
`envoyproxy/envoy:distroless-v1.40.2` (BoringSSL). The lab used a `Gateway`
with an HTTPS listener, an `HTTPRoute`, and a `BackendTLSPolicy` for the
backend.

1. Client to ingress, default: tests A and B completed with
   `X25519MLKEM768`. Test A2 did not complete. Test C completed with TLS 1.2
   and `X25519`.
2. Ingress to backend, default, with a `BackendTLSPolicy`: the upstream
   `tls_params` had a minimum of TLS 1.2 and a maximum of TLS 1.3. The
   ClientHello offered `X25519MLKEM768`, `x25519` and `secp256r1`, with the
   key shares `X25519MLKEM768` and `x25519`. The origin selected
   `X25519MLKEM768`. This differs from a hand-written Envoy (D28), where the
   default upstream is TLS 1.2 and `CLASSICAL`.
3. The Envoy Gateway API reference says that the default curves are `X25519`
   and `P-256` (D42). The measurement shows `X25519MLKEM768` first. Trust the
   measurement. Write the difference in the report.
4. Setting, server side: a `ClientTrafficPolicy` with `spec.tls.ecdhCurves`
   (`[X25519MLKEM768, X25519]`). Setting, backend side: an `EnvoyProxy` with
   `spec.backendTLS.ecdhCurves`, referenced by the `parametersRef` of the
   `GatewayClass`. Both gave the same result as the default. The Envoy
   `config_dump` showed `ecdh_curves ['X25519MLKEM768', 'X25519']`. The
   Envoy Gateway documentation says that a `Gateway` can also name an
   `EnvoyProxy` in `spec.infrastructure.parametersRef` (D101). The lab did
   not measure that. Read both objects.
5. With `[X25519]` in both objects, test A did not complete and the backend
   hop negotiated `x25519`. A group list without ML-KEM turns PQ off.
6. For the `Backend` resource (`spec.tls`), for a backend without a
   `BackendTLSPolicy`, and for a backend that has no ML-KEM, see the part
   "Gaps (second lab)".

## Istio (D32, D33)

Charts `base`, `istiod` (profile `ambient`), `cni`, `ztunnel` and `gateway`,
all 1.30.9. The ingress gateway and the sidecars run `istio/proxyv2:1.30.9-distroless`
(Envoy 1.38.10-dev, BoringSSL). ztunnel is Rust: rustls with aws-lc, built with
Rust 1.94.0.

Default results:

1. Ingress gateway, client to gateway: test A did not complete. Test B and
   test C completed with `X25519`. The status is `CLASSICAL`.
2. Gateway to backend (a `DestinationRule` with `tls.mode: SIMPLE`): the
   ClientHello offered `x25519` and `secp256r1` with one key share, `x25519`.
   The origin selected `x25519`. A sidecar that originates TLS the same way
   gave the same ClientHello. The status is `CLASSICAL`.
3. Sidecar to sidecar (`ISTIO_MUTUAL`): the ClientHello offered `x25519` and
   `secp256r1`, the key share was `x25519`, and the server selected `x25519`.
   The status is `CLASSICAL`.
4. Ambient: the ztunnel ClientHello (HBONE, port 15008) offered `x25519`,
   `secp256r1`, `secp384r1` and `X25519MLKEM768`, but it sent the key share
   `x25519` only. The server selected `x25519`. The status is `CLASSICAL`. The
   ztunnel server side accepted `X25519MLKEM768` (test A completed) and
   refused TLS 1.2. A client that sends an ML-KEM key share gets PQ.

Settings, measured in this order:

1. `meshConfig.tlsDefaults.ecdhCurves: [X25519MLKEM768, X25519]`. The gateway
   server side and the `SIMPLE` origination changed to PQ. The sidecar mTLS and
   ztunnel did not change. This agrees with the Istio reference, which says
   that mesh mTLS does not respect ECDH curves (D37).
2. `COMPLIANCE_POLICY=pqc` as an environment variable of `istiod` (helm value
   `env.COMPLIANCE_POLICY`). The gateway server side, the gateway upstream, the
   `SIMPLE` origination and the sidecar mTLS changed to PQ only: offered group
   `X25519MLKEM768`, TLS 1.3 only. Test C then failed with the alert
   "protocol version". The ambient hop did not change.
3. `COMPLIANCE_POLICY=pqc` also on the ztunnel DaemonSet (helm value `env.COMPLIANCE_POLICY`
   of the `ztunnel` chart). The ztunnel ClientHello then offered
   `X25519MLKEM768` only, with that key share, and the server selected it.
4. The source of Istio 1.30.9 describes `pqc` as "experimental" and says it
   forces `X25519MLKEM768`, TLS 1.3 and two TLS 1.3 cipher suites (D38). The
   source of ztunnel 1.30.9 sets the key exchange group list to
   `X25519MLKEM768` for this value (D39). The Istio reference of
   `pilot-discovery` documents the variable and the value `pqc`, and calls
   the policy experimental (D76). The lab did not test a workload that
   supports TLS 1.2 only. Expect that it fails to connect.
5. CAUTION: a ztunnel that is built with the OpenSSL provider stops at start
   with `COMPLIANCE_POLICY=pqc` if its OpenSSL is older than 3.5.0. The
   source has the text "COMPLIANCE_POLICY=pqc requires OpenSSL >=3.5.0"
   (D77). The lab measured the default build with the `tls-aws-lc` provider
   only (D33). Put this caution before a change that sets the variable on
   ztunnel.
6. For a public ingress gateway, setting 1 (`tlsDefaults.ecdhCurves` with
   `X25519MLKEM768` first and `X25519` second) makes the gateway `PQ` and
   keeps the classical clients. Setting 2 refuses each client that has no
   `X25519MLKEM768`. Name setting 1 first in "What to change" for a public
   gateway.

## Traefik as a Kubernetes ingress (D34)

Chart `traefik` 43.1.0, Traefik 3.8.0, Go 1.27.4, the same version as the
container of D27. The results equal D27: the server default accepts
`X25519MLKEM768` and also `SecP256r1MLKEM768` (test A2 completed), and the
backend ClientHello offers `X25519MLKEM768` and `x25519` key shares.

The backend result is for a Service port with the name `https`. The Traefik
documentation gives three cases in which the Ingress provider uses TLS to
the pod: the Service port is `443`, the name of the Service port starts with
`https`, or the Service has the annotation
`traefik.ingress.kubernetes.io/service.serversscheme: https` (D102). The lab
did not measure a Service without them. For such a Service, do not use the
backend result of this part. Read the Service (command 5 of "What to read in
a cluster"), or ask the user for the protocol of the backend port.

1. Setting, server side: a `TLSOption` with `curvePreferences: [X25519MLKEM768,
   X25519]`, selected by the annotation
   `traefik.ingress.kubernetes.io/router.tls.options: lab-pqopt@kubernetescrd`.
   Test A completed and test A2 did not.
2. A `TLSOption` with `[X25519]` turned PQ off on the server side. It did not
   change the backend ClientHello. No backend group setting exists in the
   objects that the lab used (D27).
3. The backend needs a `ServersTransport` when the origin certificate is not
   public. Annotate the Service with
   `traefik.ingress.kubernetes.io/service.serverstransport: NAMESPACE-NAME@kubernetescrd`.

## Linkerd (D35)

Chart `linkerd-control-plane` 2026.12.1 (edge-26.12.1). The proxy is
`linkerd2-proxy` 2.375.0. Its `Cargo.lock` lists rustls 0.23.46 and aws-lc-rs
1.19.0. The Linkerd project documents the mesh TLS as TLS 1.3 with the key
exchange "hybrid ML-KEM-768 + X25519" (D40).

1. Proxy to proxy, default: the ClientHello (port 4143) offered
   `X25519MLKEM768`, `x25519`, `secp256r1` and `secp384r1`, with the key shares
   `X25519MLKEM768` and `x25519`. The server selected `X25519MLKEM768`. The
   status is `PQ`.
2. The inbound proxy accepted test A and test B with `X25519MLKEM768`, did not
   complete test A2, and refused TLS 1.2.
3. The lab found no setting for the key exchange group in the chart or in the
   documentation. The lab did not test one.
4. Linkerd secures only the traffic between two meshed pods. A hop to or from
   an unmeshed workload is outside this result. See the part "Gaps (second
   lab)" for the measured hops (D90, D91).
5. Linkerd has no ingress. Its documentation tells you to mesh the ingress
   controller. Then the hop from the controller to the pod is this hop, and
   the hop from the client to the controller is the ingress result.

## Gaps (second lab)

Method: D86 and D93. Each case ran once, in a real kind cluster. The server side
of the backend hop gave the negotiated group (`openssl s_server -trace`). The
first cases use these origins: a PQ origin (`X25519MLKEM768` and `X25519`), a
classical origin (`-groups x25519`, TLS 1.3 allowed), and a TLS 1.2 origin. All
three use an ECDSA P-256 certificate. Later cases add origins that are named
where they are used.

### Envoy Gateway: backend without a BackendTLSPolicy (D87)

1. The route went to a Service with `appProtocol: https`. There was no
   `BackendTLSPolicy`. Envoy sent plain HTTP to the TLS port of the origin.
2. The client got HTTP 503. The origin logged `http request`. No TLS handshake
   took place. Envoy did not try TLS.
3. Status for this hop: `NO-TLS`, because the gateway starts no TLS. The
   request failed only because the origin accepts TLS only.
4. A second case used a backend that accepts plain HTTP on port 80 (D97). The
   gateway had an HTTPS listener and no `BackendTLSPolicy`. The upstream
   cluster had no transport socket. The client got HTTP 200, and the web
   server logged the request on the plain port. The hop is cleartext, and the
   client sees no sign of it. The status is `NO-TLS`. The lab made no wire
   capture of this hop.
5. Ask the user for the protocol of the backend port.
6. The `appProtocol` field of the Service did not start TLS in Envoy Gateway
   1.10.0.

### Envoy Gateway: BackendTLSPolicy and the `ecdhCurves` list (D88, D89)

| Backend list | PQ origin | Classical origin (x25519) | TLS 1.2 origin |
| --- | --- | --- | --- |
| default (no `ecdhCurves`) | `X25519MLKEM768` | `x25519`, TLS 1.3, HTTP 200 | `x25519`, TLS 1.2, HTTP 200 |
| `[X25519MLKEM768]` | `X25519MLKEM768` | HTTP 503, `no suitable key share` | HTTP 503, `no shared cipher` |
| `[X25519MLKEM768, X25519]` | `X25519MLKEM768` | `x25519`, TLS 1.3, HTTP 200 | HTTP 503, `no shared cipher` |

1. With the default and with `[X25519MLKEM768, X25519]`, a classical TLS 1.3
   origin gives a working hop with `x25519`. The status of the hop is
   `CLASSICAL`. The client gets no sign of it.
2. With the ML-KEM-only list, the hop to a classical origin fails (HTTP 503).
   The list is not a PQ hop for that origin. Do not write `PQ` from the list.
   The handshake fails and no group is negotiated, so do not write
   `CLASSICAL` either. The status is `UNKNOWN`, the evidence type is
   `measured` (a `log:` cell), the trap is `HANDSHAKE-FAILS` (P1), and the
   `Evidence` cell ends with "the handshake fails, traffic does not flow"
   (`openssl-tests.md`, "A hop that fails").
3. A TLS 1.2 origin with an ECDSA P-256 certificate failed with both lists
   (`no shared cipher`). The cause is the certificate curve. See the next part
   (D94).
4. Put `X25519MLKEM768` first and `X25519` second for the backend list. This
   keeps a classical TLS 1.3 backend working. Add `P-256` as a third entry
   when a TLS 1.2 backend can have an ECDSA P-256 certificate. Test the real
   backend.

### Envoy Gateway: TLS 1.2 origins, certificate type and `P-256` (D94)

The lab repeated the TLS 1.2 case with three origins: ECDSA P-256 certificate
with groups `x25519` and `P-256`, RSA certificate with `x25519`, and RSA
certificate with `x25519` and `P-256`. Envoy accepted the name `P-256` in the
list. The cells give the HTTP status and the curve of the hop.

| Backend list | ECDSA origin | RSA origin (`x25519`) | RSA origin (`x25519`, `P-256`) |
| --- | --- | --- | --- |
| default | 200, `x25519` | 200, `x25519` | 200, `x25519` |
| `[X25519MLKEM768]` | 503 | 503 | 503 |
| `[X25519MLKEM768, X25519]` | 503 | 200, `x25519` | 200, `x25519` |
| `[X25519MLKEM768, P-256]` | 200, `secp256r1` | 503 (no shared group) | 200, `secp256r1` |
| `[X25519MLKEM768, X25519, P-256]` | 200, `x25519` | 200, `x25519` | 200, `x25519` |

1. Every 503 had the origin log `no shared cipher`. Each 503 cell is a failed
   hop: the status is `UNKNOWN` with the trap `HANDSHAKE-FAILS`. Each 200 cell
   is a `CLASSICAL` hop.
2. The certificate-curve explanation is confirmed. The ECDSA origin shares
   `x25519` with the list `[X25519MLKEM768, X25519]`, and the hop still failed.
   The same list worked with an RSA certificate. The ECDSA hop worked when the
   list had `P-256`. The lab measured the effect. It did not read the OpenSSL
   source.
3. The ML-KEM-only list failed with an RSA certificate too. The Envoy
   ClientHello offered no group that a TLS 1.2 origin can use, and it offered
   no `DHE` suite. This differs from nginx and HAProxy in D85, which used
   `DHE-RSA` with an RSA origin.
4. A TLS 1.3 hop with an ECDSA certificate worked with a list that has no
   `P-256` (D89). The finding is for TLS 1.2 only.
5. The list `[X25519MLKEM768, P-256]` can fail for a classical origin that has
   `x25519` only (the RSA origin in the table). Use the three-entry list when
   you do not know the groups of the origin.

### Hello Retry Request in the controllers (D95)

The origin accepted P-256 only (`-groups P-256`) and TLS 1.3. ingress-nginx,
Traefik and Envoy Gateway (with a `BackendTLSPolicy`), all with default
settings, gave the same result:

1. The first ClientHello had the key shares `X25519MLKEM768` and `x25519`.
   The origin answered with a Hello Retry Request that selected `secp256r1`.
2. The second ClientHello had the key share `secp256r1`. The final group was
   `secp256r1`, with TLS 1.3 and HTTP 200. No controller gave an error.
3. Status for these hops: `CLASSICAL`. A Hello Retry Request costs one more
   round trip, and the client sees no sign of it. A backend that accepts P-256
   only is not an error case.

### Envoy Gateway: the `Backend` resource (D96)

Envoy Gateway 1.10.0 supports `Backend` with `spec.tls`. Its API needs the
helm value `config.envoyGateway.extensionApis.enableBackend=true`. The lab used
`caCertificateRefs` and `sni`, with no `BackendTLSPolicy`.

1. The upstream cluster had TLS. The ClientHello was the same as in the
   `BackendTLSPolicy` default: key shares `X25519MLKEM768` and `x25519`.
2. PQ origin: `X25519MLKEM768`. Classical origin: `x25519`, HTTP 200. Origin
   with P-256 only: Hello Retry Request, then `secp256r1`, HTTP 200.
3. A hop through a `Backend` is `PQ` or `CLASSICAL` by the origin, as for a
   `BackendTLSPolicy`. The API of `Backend` `spec.tls` also has `ecdhCurves`,
   `minVersion` and `maxVersion` (D101). The lab did not test a `Backend`
   with an `ecdhCurves` list, or with a `BackendTLSPolicy` on the same
   backend.

### Linkerd: hops to and from an unmeshed pod (D90, D91)

| Hop | Result |
| --- | --- |
| meshed to unmeshed, plain HTTP | cleartext HTTP on the wire, no TLS from Linkerd, `NO-TLS` |
| meshed to unmeshed, application TLS | the application hello only; the server selected `X25519MLKEM768` for the `curl` hello; Linkerd added no TLS |
| unmeshed to meshed, plain HTTP | accepted with the default policy, cleartext, `NO-TLS` |
| unmeshed to meshed, application TLS | the application hello passes; the proxy counted `tls="opaque"` |
| meshed to meshed, application TLS | mesh hello to port 4143 (`X25519MLKEM768` selected), and the application TLS inside it |

1. The proxy forwards the bytes of a hop to an unmeshed pod. It starts no TLS.
   The metric `tcp_open_total` shows `tls="no_identity"` with the reason
   `not_provided_by_service_discovery` (client side) or `no_tls_from_remote`
   (server side).
2. Application TLS on such a hop negotiates what the application and the
   server negotiate. The group is the group of the application TLS library.
   The result for the hop is not a result for Linkerd.
3. Do not report a hop to or from an unmeshed pod as `PQ` for Linkerd. Report
   `NO-TLS` for plain traffic. For application TLS, test the application
   hop.
4. A pod can start without the sidecar when the injector does not serve yet
   (the first run of the lab). List the containers of the pods before you trust
   a mesh result. Use command 1b of "What to read in a cluster". Do not print
   the full Pod object.

### ingress-nginx and Traefik: classical backend, default settings (D92)

1. Both controllers gave HTTP 200 and `x25519` (TLS 1.3) with a classical
   TLS 1.3 origin. The ClientHello had the key shares `X25519MLKEM768` and
   `x25519`. The origin picked `x25519` from the key shares. No Hello Retry
   Request took place, and no error took place.
2. Both gave HTTP 200 and `x25519` in TLS 1.2 with a TLS 1.2 origin.
3. The silent fallback of the container lab (D80 to D85) also happens in the
   controllers with default settings. A hop to a classical backend is
   `CLASSICAL`, and the client sees no sign of it.
4. The PQ origin control gave `X25519MLKEM768` in both. The result depends on
   the origin only.

## What to read in a cluster

Run each command only with the permission of the user. All are read-only.

CAUTION: the full output of a Pod, a Deployment or a DaemonSet contains the
environment variables of the containers, and these can hold secrets. Use the
`jq` filter that is given, as it is. Do not run these commands without the
pipe. A snippet in a ConfigMap or in an annotation can also hold a secret.
Do not copy a snippet into the report.

The names `ingress-nginx-controller`, `istio`, `istiod`, `ztunnel` and
`linkerd-config` are the defaults of the charts. A Helm release name or an
Istio revision changes them, for example `istiod-REVISION`. If a command
finds nothing, ask the user for the name, or write the command in "Not
checked".

1. Find the data planes: `kubectl get pods -A -o json`, piped into
   `jq -r '[.items[].spec | (.containers[], (.initContainers // [])[]) | .image] | unique | .[]'`.
   The result is the list of image names only. Look for
   `ingress-nginx/controller`, `envoyproxy/envoy`, `istio/proxyv2`,
   `istio/ztunnel`, `traefik` and `linkerd/proxy`. Command 1b gives the
   container names of each pod: `kubectl get pods -A -o json`, piped into
   `jq -r '.items[] | [.metadata.namespace, .metadata.name, ([.spec | (.containers[], (.initContainers // [])[]) | .name] | join(","))] | @tsv'`.
   A meshed pod has a container `istio-proxy` or `linkerd-proxy`. The result
   has names only.
2. ingress-nginx: `kubectl -n NAMESPACE get configmap ingress-nginx-controller -o json`,
   piped into
   `jq '.data | {"ssl-ecdh-curve","ssl-protocols",snippets:[(."http-snippet",."server-snippet",."location-snippet") | strings | split("\n")[] | select(test("ssl_"))]}'`.
   Then `kubectl get ingress -A -o json`, piped into
   `jq '[.items[] | {namespace:.metadata.namespace,name:.metadata.name,annotations:((.metadata.annotations // {}) | with_entries(select(.key | test("backend-protocol|ssl-ciphers|proxy-ssl-protocols|snippet$|^traefik.ingress.kubernetes.io")) | if (.key | test("snippet$")) then .value |= [split("\n")[] | select(test("ssl_"))] else . end))}]'`.
   The two filters print only the lines of a snippet that contain `ssl_`, for
   example `proxy_ssl_conf_command` and `proxy_ssl_protocols`. The other
   lines of a snippet stay out of the output.
3. Envoy Gateway: `kubectl get clienttrafficpolicies.gateway.envoyproxy.io -A -o yaml`,
   `kubectl get backendtlspolicies.gateway.networking.k8s.io -A -o yaml`,
   `kubectl get backends.gateway.envoyproxy.io -A -o yaml` and
   `kubectl get gatewayclasses.gateway.networking.k8s.io -o yaml` (for the
   `parametersRef`). Look for `ecdhCurves`, `minVersion`, `maxVersion`. Then
   `kubectl get envoyproxies.gateway.envoyproxy.io -A -o json`, piped into
   `jq '[.items[] | {namespace:.metadata.namespace,name:.metadata.name,backendTLS:.spec.backendTLS}]'`.
   Do not run it without the pipe: an `EnvoyProxy` can hold the environment
   variables of the proxy container and a bootstrap configuration. Then
   `kubectl get gateways.gateway.networking.k8s.io -A -o json`, piped into
   `jq '[.items[] | {namespace:.metadata.namespace,name:.metadata.name,class:.spec.gatewayClassName,parametersRef:.spec.infrastructure.parametersRef,listeners:[.spec.listeners[]? | {name,port,protocol,mode:.tls.mode}]}]'`,
   and `kubectl get httproutes.gateway.networking.k8s.io -A -o json`, piped
   into
   `jq '[.items[] | {namespace:.metadata.namespace,name:.metadata.name,parents:[.spec.parentRefs[]?.name],backends:[.spec.rules[]?.backendRefs[]? | {group,kind,name,port}]}]'`.
   The route filter leaves out the header filters of a route, which can hold
   a secret. A backend with no `kind` is a `Service`. A backend of the kind
   `Service` with no `BackendTLSPolicy` gets
   plain HTTP (D87, D97). A backend of the kind `Backend` can have `spec.tls`
   (D96). A listener with the mode `Passthrough` does not terminate TLS: the
   gateway has no `edge-backend` hop for it. If a resource type does not
   exist, the command fails. Write it in "Not checked".
4. Istio: `kubectl -n istio-system get configmap istio -o jsonpath='{.data.mesh}'`
   (look for `tlsDefaults`, `meshMTLS`). Then
   `kubectl -n istio-system get deploy istiod -o json` and
   `kubectl -n istio-system get ds ztunnel -o json`, each piped into
   `jq '[.spec.template.spec.containers[] | {image, policy:[(.env // [])[] | select(.name=="COMPLIANCE_POLICY") | .value]}]'`.
   The filter prints the image and the variable `COMPLIANCE_POLICY` only. Then
   `kubectl get destinationrules.networking.istio.io -A -o yaml` (look for
   `tls.mode`), `kubectl get gateways.networking.istio.io -A -o yaml`,
   `kubectl get peerauthentications.security.istio.io -A -o yaml`, and
   `kubectl get ns --show-labels` (look for `istio-injection` and
   `istio.io/dataplane-mode`). Do not read the `Secret` of a `credentialName`.
5. Traefik: `kubectl get tlsoptions.traefik.io -A -o yaml`,
   `kubectl get serverstransports.traefik.io -A -o yaml`, and the Ingress
   annotations with the prefix `traefik.ingress.kubernetes.io` (command 2
   prints them). The annotations `service.serversscheme` and
   `service.serverstransport` are on the Service (D102). Read them and the
   port names with `kubectl get services -A -o json`, piped into
   `jq '[.items[] | {namespace:.metadata.namespace,name:.metadata.name,ports:[.spec.ports[]? | {name,port,appProtocol}],annotations:((.metadata.annotations // {}) | with_entries(select(.key | test("^traefik.ingress.kubernetes.io"))))}]'`.
   If the user has `IngressRoute` objects, also run
   `kubectl get ingressroutes.traefik.io -A -o yaml` (look for `scheme` and
   `serversTransport`).
6. Linkerd: `kubectl get ns -o yaml` (the annotation `linkerd.io/inject`),
   `kubectl -n linkerd get configmap linkerd-config -o yaml`, and the image tag
   of the container `linkerd-proxy` (command 1 prints the images).
7. A pod that has no sidecar and no ambient label is not in the mesh. Its
   traffic is not covered by any mesh result above.

## Traps for the report

These are not trap IDs. The report has no `Notes` column. Write them as a
note at the end of the `Evidence` cell (rule 8 of `report.md`) when they
apply.

1. A default Istio mesh is `CLASSICAL` on every hop that the lab measured.
   Envoy Gateway, ingress-nginx and Linkerd negotiated `X25519MLKEM768` by
   default in the lab.
2. In Istio, `tlsDefaults.ecdhCurves` does not change the sidecar mTLS (D37).
   A report that says "ecdhCurves set, so the mesh is PQ" is wrong.
3. In Istio ambient, the server side accepts PQ, but the default client sends
   no ML-KEM key share. Test only the server side and you see PQ. Capture the
   ClientHello, or read the ztunnel environment.
4. `COMPLIANCE_POLICY=pqc` removes TLS 1.2 and the classical groups for that
   component. A peer that does not support PQ cannot connect.
5. A group list without ML-KEM turns PQ off in each data plane. The lab
   measured this with `X25519` only.
6. A load balancer in front of the ingress is a second hop. Test each hop (see
   `openssl-tests.md`). The lab measured none.
7. An old image or chart changes the result (see `egress.md`, rule 5). The
   lab measured only the versions in this file.
8. The lab data planes made no certificate check of the origin, except Envoy
   Gateway with a `BackendTLSPolicy`. The lab makes no statement about
   certificate verification.
9. A backend hop that works is not a PQ hop. A classical backend gives HTTP 200
   with `x25519` in ingress-nginx, Traefik and Envoy Gateway (D88, D92). Read
   the status of the hop from the origin, not from the HTTP status.
10. An ML-KEM-only list in Envoy Gateway breaks the hop to a classical backend
    (D89). A report that says "list set, so the hop is PQ" is wrong. A list
    without `P-256` also breaks a TLS 1.2 backend with an ECDSA P-256
    certificate (D94).
11. A Kubernetes Service with `appProtocol: https` does not make Envoy Gateway
    use TLS. A route to a Service without a `BackendTLSPolicy` is plain HTTP
    (D87). A `Backend` with `spec.tls` uses TLS without that policy (D96). A
    backend that accepts plain HTTP gives HTTP 200 and no sign of the missing
    TLS (D97).
12. Linkerd gives no TLS to an unmeshed hop (D90, D91).
13. Traefik as an ingress uses TLS to the pod only for a Service port `443`,
    a port name that starts with `https`, or the Service annotation
    `service.serversscheme: https` (D102). The lab measured the port name
    only.

## Evidence

This file uses D30 to D42, D76, D77, D80 to D97, D101 and D102 of `evidence.md`. It also names D27
and D28, the results for Traefik and Envoy outside a cluster. `proxies.md`
has those results.
