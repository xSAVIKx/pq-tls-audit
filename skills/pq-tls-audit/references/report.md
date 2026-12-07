# Report

Print the report in this format. Do not add sections. Do not change the column
names. Sort the rows of each table by provider, then by entry point name. Sort
the findings by priority, then by trap ID, then by entry point name.

An empty table keeps its line of column names and its separator line. Write
the word "none" on a line below the separator line. Do not write a table row
for it. In an empty list, write the word "none" in place of the list.

```markdown
# Post-quantum TLS audit report

- Skill version: 1.1.0
- Date (UTC): YYYY-MM-DD
- Mode: hostnames-only | <provider names with `+` between them>
- Scope: <projects, account, Regions, hostnames>
- OpenSSL: <version line> | not available

## Summary

| Hop type | PQ | CLASSICAL | NO-TLS | UNKNOWN | N/A |
| --- | --- | --- | --- | --- | --- |
| client-edge | 0 | 0 | 0 | 0 | 0 |
| edge-backend | 0 | 0 | 0 | 0 | 0 |
| service-service | 0 | 0 | 0 | 0 | 0 |

## Hop 1: client to edge

| Provider | Entry point | Endpoint | TLS policy | Status | Evidence type | Evidence | TLS 1.2 accepted | Certificate | Traps |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |

## Hop 2: edge to backend

| Provider | Entry point | Backend | Backend protocol | Status | Evidence type | Evidence | Traps |
| --- | --- | --- | --- | --- | --- | --- | --- |

## Hop 3: service to service

| Provider | From | To | Status | Evidence type | Evidence | Traps |
| --- | --- | --- | --- | --- | --- | --- |

## What to change

1. [P1] <trap ID or "no trap"> - <entry point> - <the change>

## Not checked

- <what you did not see, and why>
```

Rules for the `Mode` line:

1. Write `hostnames-only` if you had no cloud access and read no
   configuration.
2. If not, write one name for each source that you read, in this order, with
   `+` between the names: `gcp`, `aws`, `azure`, `cloudflare`, `kubernetes`,
   `proxies`. Examples: `gcp`, `gcp+aws`, `azure`, `aws+cloudflare`,
   `kubernetes`.
3. `azure` and `cloudflare` mean that you ran the inventory commands of that
   file. `kubernetes` and `proxies` mean that you read cluster objects or a
   proxy configuration. A test of a hostname alone does not change the mode.

Rules for the cells:

1. `Evidence` for `measured`: the test letter and the exact output line, for
   example ``B: Negotiated TLS1.3 group: X25519MLKEM768``. If test A2 decided
   the status, write the group that completed, for example
   ``A2: Negotiated TLS1.3 group: MLKEM1024``. For a handshake record
   that is not one of the tests A to D, start with `log:` (a log or a trace
   of the server, or a log of the provider) or with `capture:` (a packet
   capture). Then write the line that shows the group, for example
   ``log: OriginTLSKeyExchangeGroup=X25519MLKEM768``.
2. `Evidence` for `config`: the field and its value, for example
   `SslPolicy=ELBSecurityPolicy-2016-08`.
3. `Evidence` for `docs`: the statement ID from `evidence.md`, for example `D4`.
4. `Evidence` for `UNKNOWN`: the test that would decide the status. A hop with
   the trap `HANDSHAKE-FAILS` is the exception: it has the evidence type
   `measured` and the note "the handshake fails, traffic does not flow". If a rule
   gives a configuration fact for the row, write that fact first.
5. `TLS 1.2 accepted`: `yes`, `no` or `not tested`.
6. `Certificate`: the value of the line `Public Key Algorithm` of test D, for
   example `id-ecPublicKey` or `rsaEncryption`, or `not tested`. Write the
   value as test D prints it.
7. `Traps`: the trap IDs with a comma between them, or `-`.
8. A note from a rule goes at the end of the `Evidence` cell, after a
   semicolon.
9. Write one hop 1 row for each entry point. An API with two hostnames, for
   example a custom domain name and a default endpoint, has two rows. A
   Cloud Run service has one row with all its `run.app` hostnames
   (`gcp-cloud-run.md`).

Rules for "Hop 3: service to service":

1. You cannot see this hop from the cloud API. Add a row for a pair that the
   user names, for a pair that you can test from your shell with
   `openssl-tests.md`, and for each row that `egress.md` or `aws-lambda.md`
   tells you to write.
2. If the destination is not known, write "outbound HTTPS" in the `To` cell.
3. For each other internal pair that you know of, write one line in "Not
   checked".
4. A Cloud Run image has one row (`egress.md`). The exception: if the user
   names more than one endpoint for the image, write one row for each
   endpoint. Do not write two rows with the same image and the same `To`
   cell.

Before you write the file, check these points:

1. Count the rows of each status in each hop table. Copy the counts into
   "Summary". Count again after the last edit.
2. Sort the rows of each table by provider, then by entry point name.
3. Write the address sentence of "Not checked" (rule 6) if you tested a
   hostname.
4. Each line of "What to change" has the trap ID of its row. Write "no trap"
   only for a row with `-` in its `Traps` cell.

Rules for "What to change":

1. Write one line for each finding, in the form of the format above.
   `<entry point>` is a name from the row of the finding, in the words of
   that row: the `Entry point`, `Endpoint`, `Backend`, `From` or `To` cell.
   For `CERT-CLASSICAL`, write "all endpoints" (`openssl-tests.md`).
2. `<the change>` is one sentence that names the change. You can add a
   second sentence that gives the reason or the evidence ID.
3. The exception is a P2 line for a hop that no setting changes. It starts
   with the sentence "Record the risk." and then gives the architecture
   option of the trap ("Priority").

Rules for "Not checked". Always write these lines when they are true:

1. A provider that is not in scope.
2. In `hostnames-only` mode: "No cloud access. Hop 2 and hop 3 were not
   checked. A `PQ` result in hop 1 says nothing about the hops behind it."
3. Each Region, project or account that you did not scan.
4. Each `UNKNOWN` hop, with the test that would decide it. Do not write this
   line for a hop with the trap `HANDSHAKE-FAILS`.
5. If a row has a status from `azure.md` or `cloudflare.md` with the
   evidence type `docs`, or with the words "from docs": one line for each
   such provider. "Azure: docs only. The author of the skill did not measure
   it. Each `docs` status needs a test of the endpoint." For Cloudflare,
   start the line with "Cloudflare: docs only." Do not write this line for a
   provider whose rows are all `measured`.
6. If you tested a hostname with `openssl-tests.md`: "Each test reached one
   address of the hostname. If a hostname has more than one address, the
   other addresses were not tested." This line is a limit of the method.
   Write it in these words. Do not write that a hostname has one address or
   more than one address, and do not write the word "resolved", unless you
   ran a DNS lookup and read its result.
7. Always: "This skill does not cover: HTTP/3 (QUIC), UDP and QUIC
   listeners, managed databases and caches, VPN and interconnect links,
   Cognito domains, App Runner, Global Accelerator, Gateway Load Balancers,
   VPC Lattice, AppSync, Cloud Run domain mappings, Cloud Run functions
   URLs, App Engine URLs, Apigee, GCP API Gateway, Media CDN, Cloud Service
   Mesh, the Azure and Cloudflare services that `azure.md` and
   `cloudflare.md` do not name, the storage endpoints of S3 and Cloud
   Storage, and the TLS code of applications other than Cloud Run
   containers, Lambda functions and the proxies and meshes of `proxies.md`
   and `kubernetes.md`."
8. Always, as the last line: "This report contains account IDs and hostnames.
   Remove them before you share it."

## Priority

The priority tells the user what to do first. It depends on two facts: where
the hop is, and if the user can change it.

1. P1: a hop with the trap `HANDSHAKE-FAILS` (status `UNKNOWN`). Also a
   `CLASSICAL` or `NO-TLS` hop that clients on the public internet use
   or that crosses the public internet, and the user can make it better. "The
   user can make it better" means one of these: a setting makes the hop `PQ`,
   a setting changes `NO-TLS` to TLS, or the rule names an architecture
   change that makes the hop `PQ`.
2. P2: a `CLASSICAL` or `NO-TLS` hop inside the provider network. Also a
   `CLASSICAL` hop that no setting of the user changes, on the public
   internet or not. For a hop with no setting, start the line with "Record
   the risk." Then write the architecture option that the trap gives, if it
   gives one. Do not write a P1 line whose text says that no setting changes
   the hop.
3. P3: an `UNKNOWN` hop, and a trap that is for information. The exception is
   a hop with the trap `HANDSHAKE-FAILS`: it is `UNKNOWN` and it is P1.

Each trap has a priority in the file that defines it. Those priorities obey
these rules. Use these rules for a row with no trap.

Stop after you print the report. Do not offer to apply the changes.
