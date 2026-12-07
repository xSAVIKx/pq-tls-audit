# OpenSSL tests

Read this file in each mode. It gives the OpenSSL check, the tests for one
endpoint, the rules to read the output, the rule for a hop that fails, and
the traps that come from the tests.

## Check OpenSSL

1. Run `openssl version`.
2. Run `openssl list -tls-groups`.
3. The post-quantum tests need version 3.5.0 or later and a group list that
   contains `X25519MLKEM768`. LibreSSL does not qualify. The `openssl` of macOS
   is LibreSSL.
4. If the check fails, look for a second binary. On macOS with Homebrew, try
   `/opt/homebrew/opt/openssl@3/bin/openssl version`, then
   `/usr/local/opt/openssl@3/bin/openssl version`. If one of them qualifies,
   use that full path in place of `openssl` in each test.
5. If no binary qualifies and Docker is available, ask the user for permission
   to run the tests in a container. With permission, use this form:

   ```sh
   docker run --rm alpine:3.22 sh -c 'apk add -q openssl && openssl version'
   ```

   This is one `docker run` command, and rule 1 of `SKILL.md` permits it with
   the permission of the user. The `&&` is in the shell of the container,
   not in your shell call. The container uses the network to install the
   package. For a test, put the test command in place of `openssl version`.
   The session must permit `docker`.

6. If no OpenSSL 3.5 is available, do not run tests A, A2 and B.
   Run tests C and D with the OpenSSL that you have. Decide the `client-edge`
   status with the `config` and `docs` rules of the provider files. Write
   "OpenSSL 3.5 not available" in the report.

An older OpenSSL does not connect. It stops with this error:

```text
Call to SSL_CONF_cmd(-groups, X25519MLKEM768) failed
```

## Test each public endpoint

Do these steps for each hostname. Replace `HOST` and, if necessary, the port.
If the endpoint is an IP address with no hostname, remove `-servername HOST`.

macOS has no `timeout` program. If `timeout` is not installed, use
`gtimeout` in its place. Homebrew `coreutils` installs it. If `gtimeout` is
also not installed, run each test without `timeout 30`. A test of an
endpoint that does not answer then stops only when the connection attempt of
the system stops.

1. Run test A. It offers only `X25519MLKEM768`.

   ```sh
   timeout 30 openssl s_client -connect HOST:443 -servername HOST -tls1_3 \
     -groups X25519MLKEM768 </dev/null 2>&1
   ```

2. If test A does not complete, run test A2. It offers the other ML-KEM
   groups. The server selects one group. Test A2 does not show which of the
   other groups the server also accepts.

   ```sh
   timeout 30 openssl s_client -connect HOST:443 -servername HOST -tls1_3 \
     -groups SecP256r1MLKEM768:SecP384r1MLKEM1024:MLKEM1024 </dev/null 2>&1
   ```

3. Run test B. It offers the ML-KEM groups first and the classical groups
   after them. The server selects.

   ```sh
   timeout 30 openssl s_client -connect HOST:443 -servername HOST -tls1_3 \
     -groups X25519MLKEM768:SecP256r1MLKEM768:SecP384r1MLKEM1024:MLKEM1024:X25519:secp256r1:secp384r1 \
     </dev/null 2>&1
   ```

4. Run test C. It offers TLS 1.2 only.

   ```sh
   timeout 30 openssl s_client -connect HOST:443 -servername HOST -tls1_2 </dev/null 2>&1
   ```

5. Run test D. It reads the certificate.

   ```sh
   timeout 30 openssl s_client -connect HOST:443 -servername HOST </dev/null 2>/dev/null \
     | openssl x509 -noout -text | grep -e 'Signature Algorithm' -e 'Public Key Algorithm'
   ```

To make the output of a test shorter, you can add a pipe into `grep` with
one `-e` for each text, for example
`grep -e 'Negotiated TLS1.3 group' -e 'Peer Temp Key' -e 'Cipher is' -e 'Protocol' -e 'alert' -e 'closed' -e 'error' -e 'errno'`.
Do not put the character `|` in a `grep` pattern (rule 10 of `SKILL.md`).

A test completes only when the line `New, ..., Cipher is ...` has a cipher
name. A test does not complete when the line is
`New, (NONE), Cipher is (NONE)`. Use these rules:

1. Do not use the exit code. Some servers close the connection after 7 bytes
   with no alert, and `openssl` gives exit code 0. An Application Load
   Balancer on `ELBSecurityPolicy-2016-08` and an API Gateway endpoint with no
   `_PQ_` policy do this for an ML-KEM group.
2. Do not use the `Protocol:` line to decide if a test completed. A handshake
   that fails prints `Protocol: TLSv1.3` too.
3. Do not read the TLS version from the `New, TLSvX, Cipher is` line. That
   line gives the version of the cipher, not the negotiated version. A TLS 1.1
   handshake can print `New, TLSv1.0, Cipher is ECDHE-RSA-AES128-SHA`.
4. For a test that completed, read the negotiated version from the
   `Protocol:` line.
5. For a test that completed, read the group from the
   `Negotiated TLS1.3 group:` line. Write the name of that group in the
   report, also for test A2.

Read the output with these rules.

| Output | Meaning |
| --- | --- |
| `Negotiated TLS1.3 group: X25519MLKEM768` (or another ML-KEM group) | The handshake used a post-quantum key exchange. |
| A `Peer Temp Key:` line, for example `Peer Temp Key: X25519, 253 bits` or `Peer Temp Key: ECDH, prime256v1, 256 bits`, and no `Negotiated TLS1.3 group` line with an ML-KEM group | The handshake used a classical key exchange. |
| `Negotiated TLS1.3 group: <NULL>` (OpenSSL 4.1.1: `Negotiated TLS1.3 group NID: 0`, D99) and `Cipher is (NONE)`, with `alert handshake failure`, with `closed`, or with a timeout | The test did not complete. The server refused the offered groups or the TLS version. |
| A cipher name in the `Cipher is` line and `Protocol: TLSv1.2` in test C | The endpoint accepts TLS 1.2. A TLS 1.2 handshake is always classical. |
| `Peer signature type: ecdsa_...` or `rsa_...` | The server proved its identity with a classical signature. |
| `Public Key Algorithm: id-ecPublicKey` or `rsaEncryption` in test D | The certificate is classical. |
| `ML-DSA` in test D | The certificate is post-quantum. |

Decide the `client-edge` status with these rules, in this order. The evidence
type is `measured`.

1. Test B completed with an ML-KEM group: `PQ`.
2. Test B completed with a classical group: `CLASSICAL`. If test A or A2
   completed, add the note "supports PQ but does not prefer it".
3. Test B did not complete, and test C completed: `CLASSICAL`. Add the note
   "TLS 1.2 only".
4. Tests B and C did not complete, and test A or A2 completed: `PQ`.
5. No test completed: `UNKNOWN`. Add the error line.

Limits of the test:

1. The tests use TLS over TCP. They do not test HTTP/3 (QUIC).
2. A load balancer that is less than 5 minutes old can give a wrong result.
   A change of a TLS policy needed between 18 seconds and 4 minutes
   30 seconds in the measurements of the author (D46, D50). If the
   resource is new, or the result is not the same as the configuration,
   wait 5 minutes and test again.
3. The tests send no client certificate. An endpoint that requires one
   (mutual TLS) can stop the handshake. That case was not measured. If no
   test completes and the configuration of the endpoint shows mutual TLS,
   decide the status with the `config` and `docs` rules of the provider file.
   Add the note "mutual TLS: the test has no client certificate".

In a mode with cloud access, also find the owner of each endpoint.

1. Resolve the hostname with `dig +short HOST`. If `dig` is not installed,
   use `host HOST` or `getent hosts HOST`. If none of them is installed, do not
   resolve. Compare the hostname with the names in the inventory, and write
   "no DNS tool" in "Not checked".
2. Compare the result with the load balancers, distributions and domains from
   the inventory of the provider files.
3. These hostnames are provider endpoints of the user's project or account.
   They are not third parties: a `run.app` hostname, a hostname that resolves
   to `ghs.googlehosted.com`, an `execute-api.REGION.amazonaws.com` hostname
   and a `lambda-url.REGION.on.aws` hostname. The user cannot change the TLS
   setting of a `run.app` endpoint or of a Lambda function URL. If such a
   hostname is not in the inventory, add the note "not in the inventory; it
   can belong to a different project or account".
4. If the endpoint belongs to a third party, for example a CDN that is not in
   the audited account, add the trap `EDGE-NOT-YOURS`. The test describes that
   third party.
5. Then find the origin of that third party in the inventory, if the user can
   name it. Write the rows of that origin with its provider file. If the origin
   endpoint is `CLASSICAL` or `NO-TLS`, the hop from the third party to the
   origin has that status. If not, that hop is `UNKNOWN`.

In `hostnames-only` mode, do not find the owner and do not write `edge-backend`
rows.

The tests reach one address of a hostname. A hostname can have more than one
address, and the addresses can have different TLS settings. Write a line
about this in "Not checked" only as `report.md` says: as a limit, not as a
result of a DNS lookup that you did not run.

## A hop that fails

A hop where the TLS handshake fails negotiated no group, so
it is not `CLASSICAL`. Signs: HTTP 502 or 503 from the proxy, the TLS alert
`handshake_failure(40)`, `no shared cipher`, `no suitable key share`, or the
Cloudflare error 525. An example is an ML-KEM-only group list that goes to a
classical origin. Use these values for such a hop:

1. Status: `UNKNOWN`.
2. Evidence type: `measured`, because you measured the failure. Start the
   `Evidence` cell with a test letter, `log:` or `capture:`. Add the note "the
   handshake fails, traffic does not flow" at the end of the cell.
3. Trap: `HANDSHAKE-FAILS`, priority P1 ("Traps from the tests").
4. If you did not measure the failure, and a document only predicts it, do not
   use this rule. Use the rule of the provider file.

## Traps from the tests

| Trap ID | Condition | Priority |
| --- | --- | --- |
| `EDGE-NOT-YOURS` | The tested endpoint belongs to a third party. The change: find the origin of that third party and do the audit of it. | P1 if a row of that endpoint, of the hop to its origin or of its origin is `CLASSICAL` or `NO-TLS`, P3 if not |
| `TLS12-ACCEPTED` | The endpoint accepts a TLS version older than 1.3. | P3 |
| `CERT-CLASSICAL` | The certificate uses RSA or ECDSA. | P3 |
| `HANDSHAKE-FAILS` | The TLS handshake of a hop fails, and the failure was measured (HTTP 502 or 503, alert 40, `no shared cipher`, error 525). The change: make the origin or the target accept a group that the client offers. Enable `X25519MLKEM768` on the origin to get `PQ`. A classical group in the list of the proxy restores traffic, and the hop is then `CLASSICAL`. | P1 |

`EDGE-NOT-YOURS` is P1 only when the report has a `CLASSICAL` or `NO-TLS`
row for the endpoint, for the hop to its origin or for its origin (`report.md`, priority
P1). If each of those rows is `PQ` or `UNKNOWN`, the trap is for information
and the line is P3.

`HANDSHAKE-FAILS` goes with the status `UNKNOWN`, the evidence type
`measured` and the note "the handshake fails, traffic does not flow" at the end
of the `Evidence` cell ("A hop that fails"). A failed hop negotiated
no group, so do not write `CLASSICAL`. A failed hop that clients use is P1,
also when its status is `UNKNOWN`.

`CERT-CLASSICAL` is for information. Public certificate authorities do not
issue ML-DSA certificates for websites at the check date (2026-12-04), so
there is no change to make. Put the trap in the `Traps` cell of each row where
it is true. In "What to change", write one line for it with the entry point
"all endpoints".

## Evidence

This file uses D46, D50 and D99 of `evidence.md`.
