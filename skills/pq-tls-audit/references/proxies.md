# Reverse proxies: nginx, HAProxy, Caddy, Envoy, Traefik

Load when: the user runs nginx, HAProxy, Caddy, Envoy or Traefik on a VM, in
Kubernetes or as an origin, and you must decide the TLS status of a hop that
the proxy terminates or starts.

This file is not a provider file. It has no inventory and no traps. It gives
measured results for the default container images of five proxies. Use it to
read the `client-edge` hop (the proxy is the server) and the `edge-backend`
hop (the proxy is the client of an origin). The lab ran on 2026-12-05 with
local containers. `scripts/lab/proxies.sh` rebuilds it.

## How to use this file

1. Find the proxy, its version and its TLS library. A container image is a
   fact only for that image. A binary on a VM can link to another library.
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
   type `docs`, evidence `D28` (trap 4 below).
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

In every run, the server side of the lab accepted the group that the proxy
offered. An origin that does not support `X25519MLKEM768` gives a different
result. The lab does not measure that case, a Hello Retry Request or a
certificate check.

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

## Evidence

This file uses D24 to D29 of `evidence.md`. `egress.md` and D16 describe the
TLS library of a workload.
