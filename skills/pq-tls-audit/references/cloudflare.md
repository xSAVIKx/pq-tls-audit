# Cloudflare: proxy, origin connection, Workers, Tunnel, Spectrum

UNVERIFIED: built from provider documentation only. No part of this file was measured.

The author has no Cloudflare account. Each statement here comes from a page of
`developers.cloudflare.com` or `blog.cloudflare.com` that the author read on
2026-12-05. `evidence.md` gives the page for each ID (D63 to D74). A
`measured` result has priority over a `docs` result. Cloudflare changes its
post-quantum features often. If a page now says something different, use the
page and write the difference in the report.

Load when: the user names Cloudflare, or the DNS answer of a public hostname
points to Cloudflare. This file has no measured baseline. Run the tests of
`openssl-tests.md` against each public hostname.

## Evidence cells in this file

1. A rule that gives `PQ`, `CLASSICAL` or `NO-TLS` has the evidence type
   `docs`. The Evidence cell names the ID, for example `D64`.
2. A rule that gives `UNKNOWN` or `N/A` follows `SKILL.md`: the evidence type
   is `-`. The Evidence cell still names the ID of the documentation, and it
   starts with the words "from docs".
3. Where the documentation says nothing about groups, the status is `UNKNOWN`
   from docs. Run the tests of `openssl-tests.md` on each public endpoint.
4. A silence of the documentation is not a measured fact. Write it as "the
   pages that were read give no group". Do not write "no support".

## Inventory

The API commands below only read. Use the method GET. Never add a write
method, `-v`, `-i`, `--trace` or `--verbose` to a `curl` command, because
they can print the header with the token.

1. The user must set the variable `CLOUDFLARE_API_TOKEN` and, for account
   commands, `ACCOUNT_ID`. Do not print the variable. Do not ask the user to
   paste a token into the chat. Do not write the token into a file. Use a
   token with read permissions only. The page of the settings API lists
   `Zone Settings Read` (D72). If the variable is not set,
   write the API commands in "Not checked".
2. Pipe each `curl` output into `jq` with the filter that is given. The filter
   keeps the output small. It also shows `errors` and the number of pages.
3. `H` below is this text. Write it in full in each command:
   `--variable %CLOUDFLARE_API_TOKEN --expand-header "Authorization: Bearer {{CLOUDFLARE_API_TOKEN}}"`.
   `curl` then reads the token from the environment, and the token is not in
   the argument list of the process. This form needs `curl` 8.3.0 or later
   (`curl --version`). With an older `curl`, the form
   `-H "Authorization: Bearer $CLOUDFLARE_API_TOKEN"` puts the token in the
   argument list, and other users of the host can see it in the process list
   while the command runs. Tell the user this and ask for permission before
   you use that form. Without permission, or in a run with no questions,
   write the API commands in "Not checked".
4. `-m 30` stops a call after 30 seconds. If `rows` is empty and `errors` is
   not, write the error code in "Not checked". If `pages` is more than 1, run
   the command again for page 2 and so on. Add `&page=2` to a URL that has a
   `?`. Add `?page=2` to a URL that has no `?`. Keep the URL in double
   quotes: a `&` outside quotes starts a second shell command.

### Zones, DNS and edge settings

1. `curl -sS -m 30 "https://api.cloudflare.com/client/v4/zones?per_page=50" H`,
   piped into `jq '{pages:.result_info.total_pages, errors, rows:[.result[]? | {id,name,status}]}'`
   (D72, D74).
2. `curl -sS -m 30 "https://api.cloudflare.com/client/v4/zones/ZONE_ID/dns_records?per_page=1000" H`,
   piped into
   `jq '{pages:.result_info.total_pages, errors, rows:[.result[]? | select(.type=="A" or .type=="AAAA" or .type=="CNAME") | {name,type,content,proxied}]}'`.
   The field `proxied` says if the record receives the benefits of Cloudflare
   (D72). A record with `proxied` `false` does not use the Cloudflare edge for
   TLS. Test it as a plain endpoint. For a proxied record, `content` is the
   origin address or the origin hostname (D74). The filter keeps only the
   address records, so it does not print `TXT` records.
3. `curl -sS -m 30 https://api.cloudflare.com/client/v4/zones/ZONE_ID/settings/tls_1_3 H`,
   piped into `jq '{errors, value:.result.value}'`. The values are `on`,
   `zrt` and `off` (D72).
4. `curl -sS -m 30 https://api.cloudflare.com/client/v4/zones/ZONE_ID/settings/ssl H`,
   piped into `jq '{errors, value:.result.value}'`. This is the encryption
   mode (D72). The values are `off`, `flexible`, `full`, `strict` and
   `origin_pull`. The pages do not map `origin_pull` to a dashboard name. The
   author reads it as "Strict (SSL-Only Origin Pull)" (D73).
5. `curl -sS -m 30 https://api.cloudflare.com/client/v4/zones/ZONE_ID/settings/ssl_automatic_mode H`,
   piped into `jq '{errors, value:.result.value}'`. Automatic SSL/TLS can
   change the encryption mode over time (D72).
6. `curl -sS -m 30 https://api.cloudflare.com/client/v4/zones/ZONE_ID/cache/origin_post_quantum_encryption H`,
   piped into `jq '{errors, value:.result.value}'`. This API is deprecated. The values
   are `preferred`, `supported` and `off`. Cloudflare ignores the value after
   automatic key exchange selects a preference or after a compliance
   requirement is set (D66). Do not use this value as the final answer.

The pages that were read give no API call for the settings "Automatic key
exchange" and "Compliance requirements". The pages name the dashboard path
`SSL/TLS` > `Overview` > `Origin connection & post-quantum encryption`, and
they give the API values `[]`, `["pqh"]`, `["fips"]` and `["pqh", "fips"]`
for the compliance requirement (D64). Ask the user to read these two settings
in the dashboard. If the user does not answer, write "automatic key exchange
and compliance requirements not read" in "Not checked", and use the defaults
of D64 with the note "default assumed".

The encryption mode of command 4 is the mode of the zone. A configuration
rule can set a different mode for specific hostnames (D73). This file gives
no command for configuration rules, and none for the origins of Cloudflare
Load Balancing. Ask the user if a hostname has such a rule or a load
balancer. If the user does not answer, write "configuration rules and
Cloudflare Load Balancing not read" in "Not checked".

### Tunnel, Spectrum and Workers

1. `curl -sS -m 30 "https://api.cloudflare.com/client/v4/accounts/$ACCOUNT_ID/cfd_tunnel" H`,
   piped into `jq '{pages:.result_info.total_pages, errors, rows:[.result[]? | {id,name,status}]}'`.
   This is the list of tunnels of the account (D68).
2. `wrangler tunnel list`. This command is experimental (D68). Use it if the
   user has `wrangler` and no API token.
3. The connector of a tunnel is `cloudflared`. The pages that were read give
   no API call that returns its transport. Ask the user for the setting
   `--protocol` or `TUNNEL_TRANSPORT_PROTOCOL`, and for `--post-quantum` or
   `TUNNEL_POST_QUANTUM` (D68).
4. `curl -sS -m 30 "https://api.cloudflare.com/client/v4/zones/ZONE_ID/spectrum/apps" H`,
   piped into
   `jq '{pages:.result_info.total_pages, errors, rows:[.result[]? | {id,hostname:.dns.name,protocol,traffic_type,tls,origin_direct,origin_dns:.origin_dns.name}]}'`.
   Read `tls`. Its values are `off`, `flexible`, `full` and `strict`, and the
   field is optional (D71, D74). `hostname` is the name to test.
   `origin_direct` and `origin_dns` give the origin. `traffic_type` is
   `direct`, `http`, `https` or `worker` (D74).
5. `wrangler deployments list --name WORKER_NAME`. It lists the deployments of
   one Worker (D67, D74). Do not change the directory for it (rule 10 of
   `SKILL.md`). It shows no TLS data. The outgoing calls of a Worker are in
   its code. Ask the user for the destinations.

## Rules for the Cloudflare proxy, `client-edge` hop

1. Test each proxied hostname with `openssl-tests.md`. The test result decides
   the status.
2. If you cannot run the tests, read the encryption mode first (inventory
   command 4). The mode `off` uses no encryption between visitors and
   Cloudflare, and Cloudflare redirects each HTTPS request to plaintext HTTP
   (D72, D73). The status is `NO-TLS`, evidence type `docs`, evidence
   `D72, D73`. Add the trap `CF-ORIGIN-HTTP`. Do not use rules 3 and 4 for
   this zone. The setting `tls_1_3` can be `on` while the mode is `off`.
3. If you cannot run the tests and the mode is not `off`, read the setting
   `tls_1_3`. A value `on` or `zrt` gives the status `PQ`, evidence type
   `docs`, evidence `D63, D72`. Add the note "the client decides". If you did
   not read the mode, add the note "encryption mode not read".
4. Cloudflare post-quantum key agreement works only with TLS 1.3 (D63). A
   value `off` gives the status `CLASSICAL`, evidence type `docs`, evidence
   `D63, D72`. Add the trap `CF-TLS13-OFF`. If you cannot run the tests and
   you cannot read `tls_1_3`, the status is `UNKNOWN` from docs, evidence
   `D63`. Name test B in the `Evidence` cell.
5. Cloudflare states that all websites and APIs that it serves over TLS 1.3
   support hybrid key agreement, and that the connection is post-quantum only
   if the client also supports it (D63). The groups are `X25519MLKEM768`
   (recommended) and the obsolete `X25519Kyber768Draft00` (D63).
6. A Worker with a custom domain, a `workers.dev` hostname, a Pages project
   and a public R2 bucket use the same visitor-facing TLS as a proxied
   hostname (D69). Use rules 1 to 4.
7. A record with `proxied` `false` is not a Cloudflare edge hop. Test the
   hostname as a plain endpoint and use `proxies.md` or the file of the
   provider of the origin.
8. The author found no setting that selects the groups of the client hop in
   the pages that were read. Do not write a change for the groups of this
   hop other than rule 4.

## Rules for the Cloudflare origin connection, `edge-backend` hop

Rules 1 and 2 decide `NO-TLS`. Rules 3 to 8 decide the key exchange. You
cannot see the handshake between Cloudflare and the origin from your shell. A
test of the origin shows what the origin accepts. It does not show what
Cloudflare sends. For this reason a `PQ` status of this hop needs a record
of Cloudflare (rule 5).

1. Read the encryption mode (inventory command 4). The mode `off` sends no
   encryption between Cloudflare and the origin. The mode `flexible` uses
   HTTP from Cloudflare to the origin (D72). The status is `NO-TLS`, evidence
   type `docs`, evidence `D72`. Add the trap `CF-ORIGIN-HTTP`. In the mode
   `full` or `strict`, Cloudflare uses plaintext HTTP to the origin for a
   visitor request that uses `http` (D73). Add the note "an `http` visitor
   request goes to the origin over HTTP" to a row with one of these two
   modes. The mode `origin_pull` always uses TLS to the origin (D73).
2. If `ssl_automatic_mode` is not `custom`, Cloudflare can raise the mode over
   time (D72). Add the note "mode chosen by Automatic SSL/TLS".
3. Automatic key exchange applies to a zone in the mode Full, Full (strict)
   or Strict (SSL-Only Origin Pull). The API values are `full`, `strict` and
   `origin_pull` (D73). It applies when the origin negotiates TLS
   1.3 and the zone does not connect through Cloudflare Tunnel. It is
   available on all plans (D64).
4. Automatic key exchange is on for all existing zones and on by default for
   new zones. Cloudflare scans the active origins about once a month. The
   first scan can start several weeks after the setting is on. Cloudflare then
   applies the preference in stages from 1 percent to 100 percent of the
   traffic (D64). Cloudflare derives one preference for the zone from the
   traffic-weighted results of all its active origins, and it applies the
   same preference to all origins of the zone (D73).
5. If the origin supports `X25519MLKEM768`, Cloudflare prefers it (D64). Test
   the origin address itself with test A of `openssl-tests.md`. The origin
   address is `content` of the DNS record. If the origin accepts
   `X25519MLKEM768`, the status is `UNKNOWN` from docs, evidence `D64, D73`.
   In the `Evidence` cell, write "the origin accepts `X25519MLKEM768` in test
   A; the scan, the staged rollout and the other origins of the zone decide
   what Cloudflare sends; the Logpush field `OriginTLSKeyExchangeGroup`
   decides (D70)". If the user gives a Logpush record with that field, use
   it: evidence type `measured`, and the `Evidence` cell starts with `log:`
   (`report.md`). Do not write `PQ` without that record.
6. If the origin does not complete test A, or if it negotiates TLS 1.2 only,
   the status is `CLASSICAL`, evidence type `docs`, evidence `D63, D64, D69`.
   Cloudflare selects a supported classical key agreement in this case (D64).
   Add the trap `CF-ORIGIN-NO-HYBRID`. Do not use test A2 here. The status
   table of Cloudflare names only `X25519MLKEM768` for the origin connection
   (D69), so an origin that accepts only `SecP256r1MLKEM768`,
   `SecP384r1MLKEM1024` or `MLKEM1024` gets a classical key agreement.
7. If a compliance requirement `["pqh"]` is set, Cloudflare advertises hybrid
   groups only, for TLS 1.3 connections. A destination that does not support
   a hybrid group gets the error 525 (D65). The requirement applies to TLS 1.3
   connections only (D65). A working connection to an origin that completes
   test A of `openssl-tests.md` is `PQ`, evidence type `docs`, evidence
   `D65`. If the origin negotiates TLS 1.2 only, or you did not test the
   origin, a working connection does not prove a hybrid group: the status is
   `UNKNOWN` from docs, evidence `D65`, and the Logpush field
   `OriginTLSKeyExchangeGroup` decides (D70). An origin that fails with 525 is not
   a handshake result. Write the status `UNKNOWN` from docs, evidence `D65`,
   and add the trap `CF-COMPLIANCE-525`. If you or the user saw the 525 (a
   log, a Logpush record or a response), the failure is measured. Then write
   the status `UNKNOWN`, the evidence type `measured`, a `log:` evidence cell
   that ends with "the handshake fails, traffic does not flow", and the traps
   `CF-COMPLIANCE-525, HANDSHAKE-FAILS` (`openssl-tests.md`, "A hop that fails"). A requirement `["fips"]` makes
   Cloudflare advertise only FIPS-approved curves (D73). The pages that were
   read do not say if `X25519MLKEM768` is one of them. The status of a
   `["fips"]` zone is `UNKNOWN` from docs, evidence `D65, D73`.
8. If automatic key exchange is off, Cloudflare does not scan, and a
   preference that it already selected stays in use (D64). The status is
   `UNKNOWN` from docs, evidence `D64`. The deprecated API value is not
   enough (D66).
9. A zone that connects through Cloudflare Tunnel does not use automatic key
   exchange for the tunnel (D64). Use the rules for Tunnel.
10. Post-quantum signatures (ML-DSA for Authenticated Origin Pulls and Custom
    Origin Trust Store) are separate from key exchange (D64). This skill
    does not audit signatures. Do not write a status for them. If the user
    names them, write a note.

## Rules for Workers `fetch()`, `service-service` hop

1. An outgoing `fetch()` of a Worker that runs under a zone uses the origin
   connection settings of that zone (D67). This includes the compliance
   requirement (D65).
2. Test the destination with test A of `openssl-tests.md`. If the
   destination accepts `X25519MLKEM768`, the status is `UNKNOWN` from docs,
   evidence `D64, D67`. In the `Evidence` cell, write "the destination
   accepts `X25519MLKEM768` in test A; the pages that were read do not say
   that Cloudflare scans a `fetch()` destination; a handshake record of the
   destination decides". A `PQ` status of a `service-service` hop needs a
   handshake record (`egress.md`).
3. If the destination does not complete test A, the status is `CLASSICAL`,
   evidence type `docs`, evidence `D64, D67`. Cloudflare cannot change this
   hop. Record the risk.
4. A compliance requirement `["pqh"]` makes a destination without hybrid
   support fail with 525, also for a third-party API (D65, D67). Add the
   trap `CF-COMPLIANCE-525` for each destination that fails or that you did
   not test. For a 525 that you saw, also use `HANDSHAKE-FAILS` (rule 7 of
   the zone rules above).
5. A Worker that does not run under a zone of the user (for example, a
   `workers.dev`-only Worker): the status is `UNKNOWN` from docs, evidence
   `D67`. The pages that were read describe Workers "running under your zone".
6. The calls of a Worker to D1, KV, Durable Objects, R2, Workers AI and
   Hyperdrive use the Cloudflare internal network. Cloudflare manages them.
   The documentation says "most" internal connections have moved to
   `X25519MLKEM768` and that a long tail is not finished (D67, D69). The
   status is `UNKNOWN` from docs, evidence `D69`. No setting exists.
7. Workers VPC over a tunnel uses the Tunnel connector settings, not the
   zone settings (D67). Use the rules for Tunnel.
8. A blog post of 2023-09-29 says that the first rollout of `fetch()` support
   used `X25519Kyber768Draft00` (D67). Use the current documentation for the
   group names.

## Rules for Cloudflare Tunnel (`cloudflared`)

The tunnel is an outbound TLS 1.3 connection from `cloudflared` to the
Cloudflare network (D69). Write it as an `edge-backend` row. The
`Entry point` cell is the hostname or the tunnel name. The `Backend` cell is
"cloudflared connector". The `Backend protocol` cell is the transport.

1. Over the transport `quic`, `cloudflared` uses post-quantum key agreement by
   default. It falls back to a classical key agreement if it cannot connect
   (D68). With `--post-quantum` or `TUNNEL_POST_QUANTUM`, there is no
   fallback (D68).
2. The transport `http2` does not support post-quantum key agreement (D68).
   If the transport is `http2`, the status is `CLASSICAL`, evidence type
   `docs`, evidence `D68`. Add the trap `CF-TUNNEL-HTTP2`.
3. The transport value `auto` selects `quic`. If `cloudflared` cannot make UDP
   connections, it falls back to `http2` (D68). If the transport is `quic`
   or `auto` and the user says that UDP is open, the status is `PQ`,
   evidence type `docs`, evidence `D68, D69`. Add the note "classical
   fallback possible without `--post-quantum`".
4. If you did not read the transport, the status is `UNKNOWN` from docs,
   evidence `D68`. Name the settings that decide it in the Evidence cell.
5. The pages that were read give no minimum `cloudflared` version for
   post-quantum key agreement. A blog post of 2022-10-03 says that the
   feature was a beta and that it needed an update of `cloudflared` (D68).
   Ask the user for the version. If you did not read it, add the note
   "version not read".
6. The tunnel hop does not cover the connection from `cloudflared` to the
   local service. Write that hop as its own `service-service` row with the
   file of the service (`proxies.md`, `kubernetes.md`).
7. If an origin does not support hybrid groups, Cloudflare names the tunnel
   as a way to get a post-quantum connection to Cloudflare without upgrading
   the origin (D69). The connection from `cloudflared` to the origin stays
   as it is.

## Rules for Cloudflare Spectrum

1. Spectrum proxies TCP and UDP applications (D71). Read `tls` of each app.
   The tests of `openssl-tests.md` use TCP. For an app with a UDP `protocol`,
   write no row, and write the app in "Not checked". If `tls` is absent,
   the status of the two hops is `UNKNOWN` from docs, evidence `D74`. An app
   with `traffic_type` `http` or `https` is not a plain TCP proxy (D74). Add
   the note "traffic_type `http`" or "traffic_type `https`" to its rows.
2. If `tls` is `off`, Spectrum proxies the connection to the origin without
   decrypting it. The certificate that the client sees is the origin
   certificate (D71). Test the Spectrum hostname with `openssl-tests.md`.
   The handshake is then end to end with the origin, and the test decides
   the `client-edge` status. The `edge-backend` hop is `N/A` from docs,
   evidence `D71`.
3. If `tls` is `flexible`, `full` or `strict`, Spectrum terminates TLS at the
   edge. `flexible` has no TLS to the origin, `full` has TLS with no
   certificate check, and `strict` has TLS with a check (D71). The status of
   the `client-edge` hop is `UNKNOWN` from docs, evidence `D71`. Run the
   tests. The status of the `edge-backend` hop is `NO-TLS` for `flexible`
   (evidence type `docs`, evidence `D71`) and `UNKNOWN` from docs for `full`
   and `strict`, evidence `D71`.
4. The 21 pages of the Spectrum documentation that the author searched
   contain no statement about post-quantum key agreement. The page "PQC in
   Cloudflare products" does not list Spectrum (D69, D71). Do not infer
   `PQ` from the proxy rules.
5. Add the trap `CF-SPECTRUM-UNDOCUMENTED` to each Spectrum row with the
   status `UNKNOWN`.

## Traps

| Trap ID | Condition | Priority |
| --- | --- | --- |
| `CF-TLS13-OFF` | The setting `tls_1_3` of a proxied zone is `off`. The change: set `on` (D63, D72). | P1 |
| `CF-ORIGIN-HTTP` | The encryption mode is `off` or `flexible`. With `off`, the visitor hop also has no TLS. The change: use `full` or `strict`. Cloudflare recommends these two modes (D72). | P1 |
| `CF-ORIGIN-NO-HYBRID` | The origin is a public HTTPS origin that does not accept `X25519MLKEM768`. The change: enable `X25519MLKEM768` on the origin (`proxies.md`), or put the origin behind Cloudflare Tunnel (D64, D69). | P1 |
| `CF-COMPLIANCE-525` | A compliance requirement is set, and a destination of the zone or of a Worker does not support the required groups. Cloudflare returns 525 (D65). The change: check every destination before you keep the requirement. | P3 |
| `CF-TUNNEL-HTTP2` | The transport of `cloudflared` is `http2`. The change: use `quic` and, if the user wants no fallback, `--post-quantum` (D68). | P1 |
| `CF-SPECTRUM-UNDOCUMENTED` | A Spectrum app has the status `UNKNOWN`. The change: none is documented. Run the tests. Record the risk. | P3 |

## Evidence

This file uses D63 to D74 of `evidence.md`.
