# Reverse proxies: nginx, HAProxy, Caddy, Envoy, Traefik

Load when: the user runs nginx, HAProxy, Caddy, Envoy or Traefik on a VM, in
Kubernetes or as an origin, and you must decide the TLS status of a hop that
the proxy terminates or starts.

This file is not a provider file. It has no inventory and no traps. It gives
measured results for the default container images of five proxies. Use it to
read the `client-edge` hop (the proxy is the server) and the `edge-backend`
hop (the proxy is the client of an origin). The lab ran on 2026-12-05 with
local containers. `scripts/lab/proxies.sh` rebuilds it. The part "When the
origin has no ML-KEM" is a second lab with the same images. `scripts/lab/fallback.sh`
rebuilds it.

## How to use this file

1. Find the proxy, its version and its TLS library. A container image is a
   fact only for that image. A binary on a VM can link to another library.
   This file gives no command for it, and rule 1 of `SKILL.md` permits no
   command of the proxy. Read the image tag in the configuration, or ask the
   user for the output of the version command of the proxy. If you do not
   know the version, write "version not read" in the `Evidence` cell.
2. If you can run the tests of `openssl-tests.md` against the proxy, the test
   result has priority over this file (rule: `measured` over `config`).
3. If you can read the proxy configuration but cannot test, use the "Default"
   result for the image version and the "Setting" lines below. Evidence type
   `config`. Write the proxy version and the library version in the
   `Evidence` cell.
4. For the upstream role, a handshake record of the origin decides. The origin
   log shows the `key_share` of the ClientHello. The evidence type is then
   `measured`, and the `Evidence` cell starts with `log:` (`report.md`). If
   you have no record, write `UNKNOWN`. Do not write `PQ` from this file
   alone (see `egress.md`, rule 6). One exception: an Envoy upstream of the
   measured version with the default TLS version is `CLASSICAL`, evidence
   type `docs`, evidence `D28` (trap 4 below). A setting that offers ML-KEM
   does not make the hop `PQ`. The origin must select the ML-KEM group (the
   part "When the origin has no ML-KEM").
5. The results depend on the TLS library version. If the version is not the
   version in the table, write `UNKNOWN` or test.

## What was measured

Method (D29). The host sent tests A, A2, B and C of `openssl-tests.md` to a
port that the container published on `127.0.0.1`. The host used OpenSSL
3.5.10. The origin was `openssl s_server -www -trace -groups
X25519MLKEM768:X25519` in a container with OpenSSL 3.5.9, on the same docker
network as the proxy. The proxy called the origin over TLS with no
certificate check. A `curl` request to the proxy started the call. The
`ClientHello` and `ServerHello` of the trace give the offered groups, the
key shares and the selected group. Each proxy ran with no group setting
("default"), with `X25519MLKEM768:X25519` ("setting"), and with `X25519` only
("classical"). The certificate was self-signed ECDSA P-256.

In every run of this part, the origin accepted the group that the proxy
offered. An origin that does not support `X25519MLKEM768` gives a different
result. The part "When the origin has no ML-KEM" below measures that case and
the Hello Retry Request. No part of the lab measures a certificate check.

## Results

The columns "Server" and "Upstream" give the negotiated group. For the
upstream role of nginx, HAProxy, Caddy and Traefik, "offered" is the
`key_share` list of the ClientHello. For Envoy, "offered" is the
`supported_groups` list. The TLS 1.2 ClientHello of Envoy has no key share.

| Proxy | Image, library | Server default | Server with setting | Upstream default | Upstream with setting |
| --- | --- | --- | --- | --- | --- |
| nginx 1.30.8 | `nginx:stable`, OpenSSL 3.5.7 at build and 3.5.9 at run | `X25519MLKEM768` | `X25519MLKEM768` | offered `X25519MLKEM768`, `x25519`; negotiated `X25519MLKEM768` | offered `X25519MLKEM768`; negotiated `X25519MLKEM768` |
| nginx 1.31.10 | `nginx:alpine`, OpenSSL 3.5.9 | `X25519MLKEM768` | `X25519MLKEM768` | same as `nginx:stable` | same as `nginx:stable` |
| HAProxy 3.4.9 | `haproxy:lts` and `haproxy:lts-alpine`, OpenSSL 3.5.9 | `X25519MLKEM768` | `X25519MLKEM768` | offered `X25519MLKEM768`, `x25519`; negotiated `X25519MLKEM768` | offered `X25519MLKEM768`; negotiated `X25519MLKEM768` |
| Caddy 2.11.9 | `caddy:2`, Go 1.27.3 | `X25519MLKEM768` | `X25519MLKEM768` | offered `X25519MLKEM768`, `x25519`; negotiated `X25519MLKEM768` | offered `X25519MLKEM768`, `x25519`; negotiated `X25519MLKEM768` |
| Traefik 3.8.0 | `traefik:v3`, Go 1.27.4 | `X25519MLKEM768` | `X25519MLKEM768` | offered `X25519MLKEM768`, `x25519`; negotiated `X25519MLKEM768` | no setting found (see below) |
| Envoy 1.40.2 | `envoyproxy/envoy:v1.40-latest`, BoringSSL | `X25519MLKEM768` | `X25519MLKEM768` | TLS 1.2, offered `x25519`, `secp256r1`; shared group `x25519` (see below) | TLS 1.3, offered `X25519MLKEM768`, `x25519`; negotiated `X25519MLKEM768` |

The image digests are in D24 to D28.

The default server result is the same for all proxies: tests A and B
completed with `X25519MLKEM768`, and test C completed with TLS 1.2 and
`X25519`. Tests A2 differed (see each proxy).

## nginx (D24)

Images: `nginx:stable` (nginx 1.30.8) and `nginx:alpine` (nginx 1.31.10).
`nginx -V` of `nginx:stable` says "built with OpenSSL 3.5.7" and "running
with OpenSSL 3.5.9". `nginx:alpine` says "built with OpenSSL 3.5.9". The
group list comes from the OpenSSL that nginx loads at run time.

1. Server default: `X25519MLKEM768` in test B. Test A2 did not complete: the
   server did not accept `SecP256r1MLKEM768`, `SecP384r1MLKEM1024` or
   `MLKEM1024`.
2. Server setting, in the `server` block: `ssl_ecdh_curve
   X25519MLKEM768:X25519;`. The result is the same as the default. With
   `ssl_ecdh_curve X25519;` test A did not complete and test B gave `X25519`.
  
3. Upstream default: the ClientHello offered the groups `X25519MLKEM768`,
   `x25519`, `secp256r1`, `x448`, `secp384r1`, `secp521r1`, `ffdhe2048` and
   `ffdhe3072`, with the key shares
   `X25519MLKEM768` and `x25519`. The origin selected `X25519MLKEM768`.
   `proxy_pass https://...` needs no setting.
4. Upstream setting, in the `location` block: `proxy_ssl_conf_command Groups
   X25519MLKEM768:X25519;`. The ClientHello then offered `X25519MLKEM768` and
   `x25519` with one key share, `X25519MLKEM768`. With `Groups X25519;` the
   proxy offered `x25519` only and the origin selected `x25519`.
5. nginx does not check the certificate of the origin unless `proxy_ssl_verify
   on;` is set. The lab did not set it.

## HAProxy (D25)

Images: `haproxy:lts` (Debian) and `haproxy:lts-alpine`. Both are HAProxy
3.4.9, built with and running on OpenSSL 3.5.9. The two images gave the same
results.

1. Server default: `X25519MLKEM768`. Test A2 did not complete.
2. Server setting, on the `bind` line: `bind :8443 ssl crt FILE curves
   X25519MLKEM768:X25519`. With `curves X25519` test A did not complete and
   test B gave `X25519`.
3. Upstream default: the ClientHello offered `X25519MLKEM768`, `x25519`,
   `secp256r1`, `x448`, `secp384r1`, `secp521r1`, `ffdhe2048` and `ffdhe3072`,
   with the key shares `X25519MLKEM768` and `x25519`. The origin selected
   `X25519MLKEM768`.
4. Upstream setting, on the `server` line: `server origin HOST:PORT ssl
   verify none curves X25519MLKEM768:X25519`. The ClientHello offered
   `X25519MLKEM768` and `x25519`, with the key share `X25519MLKEM768`. The
   keyword `curves` worked on both `bind` and `server` lines in this version.
   The lab did not test `ssl-default-bind-curves` or `ssl-default-server-curves`.

## Caddy (D26)

Image: `caddy:2`, Caddy 2.11.9, built with Go 1.27.3. Go has its own TLS code.

1. Server default: `X25519MLKEM768`. Test A2 did not complete, so the server
   accepts only `X25519MLKEM768` of the ML-KEM groups. This differs from
   Traefik.
2. Server setting, in the `tls` block of the site: `tls CERT KEY { curves
   x25519mlkem768 x25519 }`. The result is the same as the default. With
   `curves x25519` test A did not complete.
3. Upstream default: the ClientHello offered `X25519MLKEM768`,
   `SecP256r1MLKEM768`, `SecP384r1MLKEM1024`, `x25519`, `secp256r1`,
   `secp384r1` and `secp521r1`, with the key shares
   `X25519MLKEM768` and `x25519`. The origin selected `X25519MLKEM768`.
4. Upstream setting, in the transport of `reverse_proxy`: `transport http {
   tls_curves x25519mlkem768 x25519 }`. The ClientHello offered
   `X25519MLKEM768` and `x25519`. With `tls_curves x25519` the proxy offered
   `x25519` only.
5. `GODEBUG=tlsmlkem=0` in the environment of the container, with the default
   Caddyfile: the upstream ClientHello offered `x25519` only. The server side
   still negotiated `X25519MLKEM768` in test A. The server of Caddy has its
   own curve list, and the variable did not change it.

## Traefik (D27)

Image: `traefik:v3`, Traefik 3.8.0, built with Go 1.27.4.

1. Server default: `X25519MLKEM768`. Test A2 completed with
   `SecP256r1MLKEM768`. The default server accepted a second hybrid group.
2. Server setting, in the dynamic file configuration: `tls.options.default.curvePreferences:
   [X25519MLKEM768, X25519]`. Test A gave `X25519MLKEM768`, and test A2 did not
   complete. With `[X25519]` test A did not complete. The setting works for
   these names. The lab did not test other names.
3. Upstream default: the ClientHello offered `X25519MLKEM768`,
   `SecP256r1MLKEM768`, `SecP384r1MLKEM1024`, `x25519`, `secp256r1`,
   `secp384r1` and `secp521r1`, with the key shares
   `X25519MLKEM768` and `x25519`. The origin selected `X25519MLKEM768`.
4. Upstream setting: the lab found no group setting for the `serversTransport`.
   The lab tried the `curvePreferences` of the TLS options, and it did not
   change the upstream ClientHello. The lab did not read the Traefik
   documentation for such a setting. The only change that the lab measured
   is the variable `GODEBUG=tlsmlkem=0`. With it, the upstream ClientHello
   offered no ML-KEM group, and test A of the server did not complete.

## Envoy (D28)

Image: `envoyproxy/envoy:v1.40-latest`, Envoy 1.40.2, BoringSSL (the version
string of BoringSSL is not in the output of `--version`).

1. Server default: `X25519MLKEM768`. The `DownstreamTlsContext` had no
   `ecdh_curves`. Test A2 did not complete.
2. Server setting: `tls_params: { ecdh_curves: [X25519MLKEM768, X25519] }` in
   `common_tls_context` of the `DownstreamTlsContext`. The result is the same
   as the default. With `[X25519]` test A did not complete.
3. Upstream default: the proxy sent a TLS 1.2 ClientHello. The offered groups
   were `x25519` and `secp256r1`, and there was no key share. The origin
   negotiated TLS 1.2 with the cipher `ECDHE-ECDSA-AES128-GCM-SHA256`. The
   origin status page gave the shared group `x25519`. The status of this hop
   is `CLASSICAL`. The cause: the default highest TLS version of an upstream
   context is 1.2.
4. Upstream with TLS 1.3 only (`tls_maximum_protocol_version: TLSv1_3` in the
   `tls_params` of the `UpstreamTlsContext`) and no `ecdh_curves`: the
   ClientHello offered `X25519MLKEM768`, `x25519` and `secp256r1`, with the
   key shares `X25519MLKEM768` and `x25519`. The origin selected
   `X25519MLKEM768`.
5. Upstream setting: `tls_params: { tls_maximum_protocol_version: TLSv1_3,
   ecdh_curves: [X25519MLKEM768, X25519] }`. The ClientHello offered
   `X25519MLKEM768` and `x25519`. The origin selected `X25519MLKEM768`.
   The lab did not measure `ecdh_curves` with the default TLS version. A first
   attempt with `ecdh_curves` and TLS 1.2 gave HTTP 503, and the origin
   logged "no shared cipher".

## When the origin has no ML-KEM

The lab of the first part used an origin that supports `X25519MLKEM768`. The
lab of this part uses origins that do not. It answers two questions. Does a
proxy that offers ML-KEM still connect to a classical origin? Which group does
the connection use then? `scripts/lab/fallback.sh` rebuilds it.

Method (D80). The origin was `openssl s_server -www -trace` in a container
with OpenSSL 3.5.9. The proxy was the TLS client and the container image of
the first part. A `curl` request from the host to the published port of the
proxy started one upstream call. The trace of the origin gives the
ClientHello, the Hello Retry Request (HRR, a ServerHello with the fixed random
value of RFC 8446), the final group and the alert. The log and the response of
the proxy give the error. The lab ran each case one time.

| Origin | TLS versions | Groups | Certificate |
| --- | --- | --- | --- |
| O1 | 1.2 and 1.3 | `x25519` | ECDSA P-256 |
| O2 | 1.2 and 1.3 | `secp256r1` | ECDSA P-256 |
| O3 | 1.2 only | `x25519`, `secp256r1` | ECDSA P-256 |
| O3R | 1.2 only | `x25519`, `secp256r1` | RSA 2048 |

The proxy settings are the nginx and HAProxy settings of the first part.
"pq" is `proxy_ssl_conf_command Groups X25519MLKEM768:X25519;` for nginx. "pq
only" is `Groups X25519MLKEM768;` for nginx and `curves X25519MLKEM768` on the
`server` line for HAProxy. "TLS 1.3" for Envoy is `tls_maximum_protocol_version:
TLSv1_3`. Each cell gives the HTTP status through the proxy, then the
handshake. "HRR" means that the origin sent a Hello Retry Request, and the
proxy sent a second ClientHello.

| Client | O1 `x25519` | O2 `secp256r1` | O3 TLS 1.2, ECDSA | O3R TLS 1.2, RSA |
| --- | --- | --- | --- | --- |
| nginx default (D81) | 200; no HRR; TLS 1.3 `x25519` | 200; HRR; TLS 1.3 `secp256r1` | 200; TLS 1.2 `x25519` | 200; TLS 1.2 `x25519` |
| nginx pq (D81, D85) | 200; HRR; TLS 1.3 `x25519` | 502; alert 40 | 502; alert 40 | 200; TLS 1.2 `x25519` |
| nginx pq only (D81, D85) | 502; alert 40 | 502; alert 40 | 502; alert 40 | 200; TLS 1.2, `DHE-RSA`, no named group |
| HAProxy default (D82) | 200; no HRR; TLS 1.3 `x25519` | 200; HRR; TLS 1.3 `secp256r1` | 200; TLS 1.2 `x25519` | 200; TLS 1.2 `x25519` |
| HAProxy pq only (D82, D85) | 503; alert 40 | 503; alert 40 | 503; alert 40 | 200; TLS 1.2, `DHE-RSA`, no named group |
| Caddy default (D83) | 200; no HRR; TLS 1.3 `x25519` | 200; HRR; TLS 1.3 `secp256r1` | 200; TLS 1.2 `x25519` | 200; TLS 1.2 `x25519` |
| Traefik default (D83) | 200; no HRR; TLS 1.3 `x25519` | 200; HRR; TLS 1.3 `secp256r1` | 200; TLS 1.2 `x25519` | 200; TLS 1.2 `x25519` |
| Envoy default (D84) | 200; TLS 1.2 `x25519` | 200; TLS 1.2 `secp256r1` | 200; TLS 1.2 `x25519` | 200; TLS 1.2 `x25519` |
| Envoy TLS 1.3 (D84) | 200; no HRR; TLS 1.3 `x25519` | 200; HRR; TLS 1.3 `secp256r1` | 200; TLS 1.2 `x25519` | 200; TLS 1.2 `x25519` |

"alert 40" is the TLS alert `handshake_failure(40)` that the origin sent. In
each of the 36 cases, no connection used an ML-KEM group. Each case with HTTP
status 200 is a `CLASSICAL` hop. The 200 status and the absence of an error do
not show a post-quantum exchange. Each case with HTTP 502 or 503 and alert 40
is a failed hop: the status is `UNKNOWN` (rule 5 below, `openssl-tests.md`,
"A hop that fails").

What the trace shows:

1. The default client of nginx, HAProxy, Caddy and Traefik sends the key shares
   `X25519MLKEM768` and `x25519`. O1 selects the `x25519` share, and the
   handshake needs one round trip. There is no error and no log line.
2. O2 supports neither key share. It sends an HRR with `secp256r1`. The
   default client lists `secp256r1` in its supported groups, so it sends a
   second ClientHello with a `secp256r1` key share, and the handshake
   completes. The same proxies behave in the same way.
3. With `Groups X25519MLKEM768:X25519`, nginx sends one key share,
   `X25519MLKEM768`. O1 sends an HRR with `x25519`, and the second ClientHello
   completes the handshake. O2 has no group that nginx lists, so it sends the
   alert and nginx returns 502.
4. With an ML-KEM group only, nginx and HAProxy send `X25519MLKEM768` as the
   only group. A classical origin that supports TLS 1.3 sends the alert. The
   origin logs `no suitable key share`. The client of the proxy gets an
   error status.
5. nginx logs the failure as `SSL_do_handshake() failed (SSL: error:0A000410:SSL
   routines::ssl/tls alert handshake failure:SSL alert number 40) while
   SSL handshaking to upstream`, and the client sees `502 Bad Gateway`.
6. HAProxy answers `503 Service Unavailable`. Its log line has the
   termination state `SC--` and a time of approximately 3 seconds. The origin
   received four ClientHellos in that time. HAProxy writes no TLS error text
   to its log.
7. Caddy, Traefik and Envoy had no ML-KEM-only setting in this lab. Their
   default results are in the table.
8. Envoy with the default TLS version sends no key share and uses TLS 1.2 to
   each origin. It does not try ML-KEM, so it has no HRR (D28, D84).
9. The origin O3 has TLS 1.2 only. A TLS 1.3 client falls back to TLS 1.2
   with `x25519`. This needs a client group that fits the certificate: with
   the ECDSA P-256 certificate of O3, the `X25519MLKEM768:X25519` list of
   nginx failed with `no shared cipher` and alert 40. With the RSA certificate
   of O3R, the same list completed with `ECDHE-RSA` and `x25519` (D85).
10. With the RSA certificate of O3R, the ML-KEM-only setting of nginx and
    HAProxy also completed, with HTTP 200. The cipher was
    `DHE-RSA-AES256-GCM-SHA384`. The connection used TLS 1.2 and a
    finite-field exchange, and no ML-KEM group (D85). A proxy setting for
    ML-KEM only does not guarantee a post-quantum hop, also when the proxy
    gives no error.

Rules for the auditor:

1. The origin decides the status of an upstream hop. The group list of the
   proxy only limits what the proxy can offer. A list with ML-KEM does not
   give `PQ`.
2. If the origin trace shows a final group that is not an ML-KEM group, the
   status is `CLASSICAL`, evidence type `measured`, with a `log:` evidence
   cell. This is true when the proxy has an ML-KEM setting and shows no
   error. An HRR in the trace is not an error. Read the final ServerHello.
3. If you can reach the origin, test the origin itself with test A and test B
   of `openssl-tests.md`. Test A that does not complete shows that the origin
   has no ML-KEM. In the lab, each proxy hop to such an origin was either
   `CLASSICAL` (HTTP 200) or a failed hop (`UNKNOWN`, trap `HANDSHAKE-FAILS`).
4. A proxy that offers ML-KEM and a classical group falls back to the
   classical group with no error (rows `default` and `pq` of O1, O2). The hop
   becomes `CLASSICAL`. In "What to change", name the origin, not the
   proxy. The proxy setting is not the cause.
5. A proxy that offers ML-KEM only (nginx `Groups X25519MLKEM768`, HAProxy
   `curves X25519MLKEM768`) failed against each classical origin that
   supports TLS 1.3 in the lab. If the user runs such a setting, and the
   origin has no ML-KEM, the user sees HTTP 502 or 503. The handshake fails
   and no group is negotiated, so the hop is not `CLASSICAL`. The status is
   `UNKNOWN`, the evidence type is `measured` (a `log:` cell with the HTTP
   status and the alert or log text), the trap is `HANDSHAKE-FAILS` (P1), and
   the `Evidence` cell ends with "the handshake fails, traffic does not
   flow". Test A against the origin that does not complete shows that the
   origin has no ML-KEM; it is not the evidence of the failure. Test the
   origin before you advise this setting. If you cannot test the origin, and
   you did not see the failure, the status is `UNKNOWN` with the evidence
   type `-` and no trap. Write the setting in the `Backend protocol` cell.
6. If you read only the configuration of the proxy, and you cannot test the
   origin, use `UNKNOWN` for the upstream hop (rule 4 of "How to use this
   file"). Name the test that decides it: the handshake log of the origin.
7. An origin with TLS 1.2 only and an RSA certificate completed with each
   proxy and each setting of this lab (the column O3R). Do not use "no
   error" as evidence of `PQ`. This is not a rule for each proxy: Caddy,
   Traefik and Envoy had no ML-KEM-only setting here, and Envoy Gateway with
   an ML-KEM-only list failed against such an origin (D94 in
   `kubernetes.md`).

The lab did not measure these cases:

1. An origin that is not OpenSSL: Go, Java, BoringSSL, IIS, a hardware load
   balancer, or a middlebox that drops a large ClientHello. The ClientHello
   with an ML-KEM key share had 1438 to 1542 bytes in the lab.
2. A certificate check of the origin, other proxy versions, and other
   libraries than the images of the first part.
3. More than one request for each case. The lab does not state the frequency of
   a retry or of a fallback.
4. Caddy, Traefik and Envoy with an ML-KEM-only upstream setting. Envoy has
   `ecdh_curves` (D28). Caddy has `tls_curves` (D26). Traefik has no setting
   that the lab found (D27).
5. Istio, Linkerd and the other proxies of `kubernetes.md`.

## Traps for the report

These are not trap IDs of a provider file. The report has no `Notes` column.
Write them as a note at the end of the `Evidence` cell (rule 8 of
`report.md`) when they apply.

1. An old image changes the result. A proxy that links to OpenSSL 3.0 or
   older does not offer ML-KEM. The lab did not measure an old image. See
   `egress.md`, rule 5.
2. An explicit group list without ML-KEM turns the post-quantum exchange off.
   The lab measured this for `X25519` only on every proxy that has a setting.
3. A proxy in front of a managed load balancer is a second hop. Test each hop
   (see `openssl-tests.md`).
4. Envoy upstream with the default TLS version is `CLASSICAL` (D28).
5. The proxy reaches the origin with no certificate check in the lab. The lab
   makes no statement about certificate verification.
6. A classical origin makes the upstream hop `CLASSICAL`, also with an ML-KEM
   setting on the proxy and an HTTP 200 result (D80 to D85).
7. An ML-KEM-only upstream setting fails against a classical origin that
   supports TLS 1.3 (HTTP 502 or 503 in the lab). A failed hop is `UNKNOWN`
   with the trap `HANDSHAKE-FAILS`, not `CLASSICAL`. Against a TLS 1.2 origin
   with an RSA certificate, it completes with no ML-KEM group (D85), and the
   hop is `CLASSICAL`.

## Evidence

This file uses D24 to D29, D80 to D85 and D94 of `evidence.md`. `egress.md` and D16 describe the
TLS library of a workload.
