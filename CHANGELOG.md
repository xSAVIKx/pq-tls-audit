# Changelog

## 1.1.0 - 2026-12-07

Optional tool setup and a self-test, an eval kit, least-privilege permission
files, CI workflow, and new references: reverse proxies, Kubernetes, more GCP
load balancer types, and Azure and Cloudflare from documentation only.

- URL-fetched runs. `SKILL.md` rule 11 tells an agent that got the file from a
  URL to get each reference file with `curl -fsSL` first, from the same base
  URL and the same version tag only, because a URL read tool can summarize a
  page and drop required rules. It uses the URL read tool only if `curl` is not
  available or is refused. The README updates "Agents with no skill support"
  and the `"Bash(curl:*)"` row of the allowlist table.

- CI. `.github/workflows/check.yml` runs `scripts/check.sh`, shellcheck, the
  Linux and Windows self-tests with the setup scripts, and PSScriptAnalyzer on
  each push and pull request. The README has a section for it.

- Least-privilege access. `docs/permissions/gcp-custom-role.yaml` (tested on one
  GCP project) and `docs/permissions/aws-iam-policy.json` (not tested) list the
  rights that the skill commands need. The README keeps `ReadOnlyAccess` and
  `roles/viewer` as the simple option.

- Report format. `references/report.md` has a short list of points to check
  before the file is written (Summary counts, sort order, address sentence,
  trap ID of each line). `gcp.md` and `gcp-cloud-run.md` say to cite D15 only
  for a serverless NEG behind a load balancer, not D44 and D48. New rule
  CHANGE-NOTRAP of `scripts/check-report.py`, with the fixture
  `invalid-change-no-trap-id.md`. A full GCP run showed these faults.

- Windows. `scripts/setup/check-tools.ps1`, `scripts/setup/install-tools.ps1`,
  `scripts/selftest.ps1` and `scripts/setup/lib.ps1` are PowerShell 7 versions
  of the shell scripts, with the same output and exit codes.
  `install-tools.ps1` prints the plan first, runs it only with `-Yes`, and
  knows winget, Scoop and Chocolatey (in that order; without administrator
  rights, Scoop first). It never asks for administrator rights: when the plan
  needs them, it says so and stops. `-DryRun`, `-WithCloudCli` and
  `-PackageManager` are the other options. On Linux and macOS the scripts check
  and test, and `install-tools.ps1` names `install-tools.sh`. New
  `references/windows.md`: use WSL or Git Bash and the commands as written, or
  the PowerShell 7 forms of the OpenSSL tests (a thread job with
  `Wait-Job -Timeout` and `Stop-Job` in place of `timeout`). `SKILL.md` routes to it, and
  rule 1 permits `nslookup` and `Resolve-DnsName` on Windows. Evidence ID D99:
  a run on one Windows Server 2025 VM with OpenSSL 4.1.1 from Chocolatey and
  from winget, and OpenSSL 4.1.0 from Git for Windows. `selftest.ps1` passed
  with each. `openssl-tests.md` names the line that OpenSSL 4.1.1 prints for a
  failed test. `scripts/check.sh` parses the `.ps1` scripts when `pwsh` is
  installed, and runs PSScriptAnalyzer when that module is installed. The
  README gives the tested matrix and what was not tested (Windows 11, ARM64,
  Scoop). The fixture `invalid-evidence-id-unknown.md` now uses the unknown ID
  D999, because D99 exists.
- Eval kit. `scripts/check-report.sh` checks a report against the format rules
  of `report.md`: the sections and their order, the table columns, the status
  values, the evidence types, the evidence IDs, the trap IDs, the priority
  lines, the summary counts, and the hard rules that a script can check (for
  example: no `PQ` for egress without a measurement, no P1 line for a trap that
  has no P1 priority, one Cloud Run row for each image). It prints one line for
  each violation and exits with 1. `check-report.sh --list-rules` prints the
  rules that it does not check. `evals/fixtures/` has 11 valid and 9 invalid
  reports, and `evals/scenarios.md` has 16 prompt scenarios for a person or a
  later harness. `scripts/check.sh` runs the checker over the fixtures. It needs
  `python3`, and installs nothing.
- `SKILL.md` is shorter than on `next`. No rule changes. Three
  parts move to reference files that `SKILL.md` routes to. New
  `references/scope.md` has the scope commands for GCP and AWS, the AWS profile
  rule and the list of modes. The agent reads it when the user did not limit
  the audit to hostnames. New `references/provider-files.md` has the parts of
  a provider file. `references/openssl-tests.md` has the signs and the values
  of "A hop that fails", and `SKILL.md` keeps the status, the evidence type and
  the trap of that rule.
- Failed hops. A hop where the TLS handshake fails (HTTP 502 or 503, alert 40,
  `no shared cipher`, Cloudflare 525) negotiated no group. Its status is
  `UNKNOWN`, not `CLASSICAL`. The evidence type is `measured`, the note is "the
  handshake fails, traffic does not flow", and the new trap `HANDSHAKE-FAILS`
  has priority P1. The rule is in `SKILL.md`, `report.md`, `openssl-tests.md`,
  `proxies.md`, `kubernetes.md` and `cloudflare.md`. Scenarios S15 and S16 and
  the Envoy Gateway fixture use it. `check-report.py` has the rule
  `HANDSHAKE-STATUS` and the new invalid fixture
  `invalid-handshake-fails-status-classical.md`.
- `references/azure.md` and `references/cloudflare.md`: two provider references
  built from provider documentation only. The author has no Azure or
  Cloudflare account, so nothing in them is measured. Each file starts with
  the banner "UNVERIFIED". Azure covers Front Door (key exchange policy
  `Standard`, `Enhanced`, `Custom`), Application Gateway v2, API Management,
  App Service, Container Apps and Load Balancer. Cloudflare covers the proxy,
  the origin connection (automatic key exchange and compliance requirements),
  Workers `fetch()`, Tunnel and Spectrum. Each file gives read-only commands
  and status rules with `docs` evidence. Where the docs give no group, the
  status is `UNKNOWN` and the agent must run the OpenSSL tests. Evidence IDs
  D53 to D72 in `evidence.md`, dated 2026-12-05. `SKILL.md` routes to both
  files and permits their read-only commands. `report.md` has a line for
  "docs only" providers.
- `references/proxies.md`: measured post-quantum key exchange results for
  nginx, HAProxy, Caddy, Envoy and Traefik, as a TLS server and as a TLS client
  of an origin, with the settings that change them. `SKILL.md` routes to it when
  the user runs one of these proxies. Evidence IDs D24 to D29 in `evidence.md`,
  measured 2026-12-05 with local containers.
- `scripts/lab/proxies.sh`: rebuilds the proxy lab with docker.
- `references/proxies.md`, part "When the origin has no ML-KEM": measured
  results of the upstream TLS client of nginx, HAProxy, Caddy, Traefik and
  Envoy against three origins that do not support `X25519MLKEM768` (`x25519`
  only, `secp256r1` only, TLS 1.2 only with an ECDSA or an RSA certificate).
  In 36 cases, no connection used an ML-KEM group. Clients that offer ML-KEM
  and a classical group fall back with no error, and the hop is `CLASSICAL`.
  An ML-KEM-only list of nginx or HAProxy gave HTTP 502 or 503 against the
  origins with TLS 1.3. It gave HTTP 200 with TLS 1.2 and no ML-KEM group
  against a TLS 1.2 origin with an RSA certificate. The part gives the rules for
  the auditor. Evidence IDs D80 to D85 in `evidence.md`. `scripts/lab/fallback.sh`
  rebuilds the lab. Two new valid fixtures (an AWS Network Load Balancer, and an
  nginx upstream in `proxies` mode), one new invalid fixture, and the scenario S15.
- `references/kubernetes.md`: measured post-quantum key exchange results for
  ingress-nginx, Envoy Gateway, Istio (ingress gateway, sidecar mTLS, ambient
  ztunnel), Traefik as an ingress and Linkerd, in a real kind cluster. It gives
  the setting that enables PQ in each data plane (for Istio,
  `COMPLIANCE_POLICY=pqc`), and read-only `kubectl get` commands for the
  auditor. `SKILL.md` routes to it. Evidence IDs D30 to D42 in `evidence.md`,
  measured 2026-12-05. A default Istio mesh is `CLASSICAL` on every measured hop.
- `scripts/lab/kubernetes.sh`: rebuilds the Kubernetes lab with kind and helm.
- `references/kubernetes.md`, part "Gaps (second lab)": three gaps of the first
  Kubernetes lab, measured 2026-12-05 in a real kind cluster, one run for each
  case. Envoy Gateway with no `BackendTLSPolicy` sends plain HTTP to the TLS
  port of the backend, and the request fails with HTTP 503. With a
  `BackendTLSPolicy`, the default and the list `[X25519MLKEM768, X25519]` give
  `x25519` against a classical backend. The ML-KEM-only list gives HTTP 503
  against a classical backend. Linkerd adds no TLS to a hop to or from an
  unmeshed pod. ingress-nginx and Traefik fall back to `x25519` with default
  settings, as the proxies did in the container lab. Evidence IDs D86 to D92 in
  `evidence.md`. New rows in "Traps for the report".
- `scripts/lab/kubernetes-gaps.sh`: rebuilds these measurements with kind and
  helm. One new valid fixture (Envoy Gateway with an ML-KEM-only list and a
  classical backend) and the scenario S16.
- Third Kubernetes lab, measured 2026-12-05 in a real kind cluster, one run for
  each case. It closes the items that the second lab did not measure. The
  failure of Envoy Gateway `ecdhCurves` lists with a TLS 1.2 backend is caused
  by the certificate curve: an ECDSA P-256 certificate needs `P-256` in the
  list, and an RSA certificate works with `X25519`. A Hello Retry Request to a
  backend that accepts P-256 only is silent in ingress-nginx, Traefik and Envoy
  Gateway (final group `secp256r1`). The Envoy Gateway `Backend` resource with
  `spec.tls` gives the same result as a `BackendTLSPolicy`. A backend that
  accepts plain HTTP gives HTTP 200 with no TLS in Envoy Gateway. Evidence IDs
  D93 to D97. `kubernetes-gaps.sh` has two new targets, `eg-more` and
  `ingress-hrr`, and the option `--reuse`.
- `references/gcp.md`: the backend protocol `HTTP2` on the global external
  Application Load Balancer, measured 2026-12-05. The backend hop stays
  classical `x25519`. Only the ALPN value changes. Evidence ID D98.
- `references/gcp.md`: more Google Cloud load balancer types, measured
  2026-12-05. A table finds the type from `loadBalancingScheme`, `region` and
  the target of a forwarding rule. The regional external and the regional
  internal Application Load Balancer and the global external proxy Network
  Load Balancer are `PQ` on the client hop by default and with `ENABLED`, and
  `CLASSICAL` with `DEFERRED`. The backend hop is `CLASSICAL` (`x25519`) for
  each measured type, and the SSL policy does not change it. The hop to a
  backend bucket stays `UNKNOWN`. A new part "Wait before a second test" gives
  the measured times of a policy change. `SKILL.md` names these types in the
  line of `gcp.md`.
- `references/gcp.md`: a new part "GKE Gateway". The GatewayClass
  `gke-l7-global-external-managed` is a global external Application Load
  Balancer. A `GCPGatewayPolicy` attaches the SSL policy. The read-only
  commands `kubectl get gateways.gateway.networking.k8s.io` and
  `kubectl get gcpgatewaypolicies.networking.gke.io` need the permission of
  the user. New trap `GCP-GKE-APPPROTOCOL`.
- `references/aws-elb.md`: the Network Load Balancer is now measured. A `TLS`
  listener has the same policy rules as an `HTTPS` listener. The hop to a
  `TLS` target follows the policy of the listener. A `TCP` listener is end to
  end, so the result is the result of the target. A target that the agent
  cannot reach stays `UNKNOWN`. A new line says that App Runner and Global
  Accelerator are not covered and not measured.
- `references/evidence.md`: IDs D43 to D52. D43 to D46 and D50 to D52 are
  measurements of 2026-12-05. D47 to D49 are provider documentation.
- Corrections of older text that the new data contradicts. No older evidence
  line changed.
  - `aws-elb.md`, rule 8 of the `edge-backend` rules: the note "measured on
    an Application Load Balancer only" was for each Network Load Balancer.
    It is now only for a Network Load Balancer with more than one `TLS`
    listener.
  - `openssl-tests.md`: "A change of a TLS policy can need 2 minutes to
    apply" is now "between 18 seconds and 4 minutes 30 seconds in the
    measurements". A regional SSL policy on GCP needed up to 4 minutes
    30 seconds.
  - D15 gives 81 seconds for a global SSL policy. The new measurement gave
    approximately 30 seconds. D15 stays as it is, and D46 names the two
    values.

- `scripts/setup/check-tools.sh`: prints one line for each tool that the skill
  uses. With `--strict` it exits 1 when a required tool is missing.
- `scripts/setup/install-tools.sh`: installs missing tools with apt, apk, dnf or
  Homebrew. It prints the plan first and has `--dry-run`. It uses `sudo` only
  with `--yes`. It does not replace the system OpenSSL. It offers a container
  fallback when the OS package is older than 3.5. It installs `gcloud` and
  `aws` only with `--with-cloud-cli`.
- `scripts/selftest.sh`: checks the parsing rules of `openssl-tests.md`, a local
  `openssl s_server` with and without ML-KEM, and public endpoints.
- `scripts/check.sh`: runs `sh -n` and `shellcheck` on the scripts.
- Tests of `scripts/setup/install-tools.sh` (2026-12-05). The author ran
  `--dry-run` and then `--yes` as root in fresh containers. Result: `fedora:44`
  (OpenSSL 3.5.9 installed), `rockylinux:9` (3.5.9 present), `debian:13`
  (3.5.10 installed) and `alpine:3.22` (3.5.10 installed) all end with exit 0,
  ML-KEM groups listed and `selftest.sh` 19 of 19. `fedora:42` (3.2.6),
  `almalinux:8` (1.1.1k) and `debian:12` (3.0.22) end with exit 1, because the
  OS OpenSSL is older than 3.5 and the container has no docker. The macOS and
  Homebrew path got a desk check only. It is not tested on a real Mac. The
  README has the table.
  - Fix: on dnf, the script no longer installs weak dependencies. On
    `almalinux:8` it installed 20 MB of GeoIP data for `bind-utils`.
  - Fix: on a Mac with an old `openssl@3`, the plan uses `brew upgrade`.
    `brew install` does not upgrade an installed formula.
  - Fix: when the package lists are empty (apt, apk), the plan says that the
    repository version is not known. It no longer prints "candidate: unknown".
  - Fix: the OS line says "fedora or RHEL family" for Rocky and Alma Linux.

- Fixes after an independent review of this branch (2026-12-05). The author
  checked each finding against the provider pages or with a test.
  - Evidence rows corrected in place: D3 (the Network Load Balancer page lists
    no `CNSA2` policy), D48 (the first URL returned HTTP 404; the new URL has
    no statement about TLS), D55 (the `cdn` extension needs Azure CLI 2.85.0
    and has the options `--server-tls-group-policy` and `--server-tls-groups`),
    D62 (the default Schannel groups and the minimum Windows builds), D38 and
    D39 (type `provider source code`). New rows D73 to D79.
  - `cloudflare.md`: the encryption mode `off` gives `NO-TLS` on the visitor
    hop, also when `tls_1_3` is `on`. The origin hop and a Worker `fetch()`
    are `UNKNOWN` without a record of the handshake. Before, a test of the
    origin gave `PQ` from `docs`. An origin that does not accept
    `X25519MLKEM768` is `CLASSICAL`, also if it accepts a different ML-KEM
    group. The `curl` commands keep the token out of the argument list
    (`--variable`, `curl` 8.3.0), have a time limit, show API errors and the
    number of pages, and keep the origin address and the Spectrum hostname.
    `wrangler deployments list --name` needs no change of directory.
  - `azure.md`: `az extension list` first, because the Azure CLI installs a
    missing extension automatically. New commands for the routing rules of
    Application Gateway, for function apps and for Front Door (classic). A
    Schannel client with the default groups is `CLASSICAL` from docs. The
    Load Balancer row has the test result of the backend, as on AWS and GCP.
  - `gcp.md`: the trap `GCP-GKE-APPPROTOCOL` is only for a pod that serves
    TLS or a Service with the Ingress annotation. No row for the `serve404`
    and `serve500` backend services of a Gateway. The table of load balancer
    types has lines for a target HTTP proxy, a target TCP proxy and the
    pass-through types. The `kubectl` commands use full resource names.
  - `kubernetes.md`: `jq` filters for the `kubectl get` commands, so that the
    environment variables of containers are not printed. Without a handshake
    record, a measured classical default is `CLASSICAL` from `docs`, and each
    other case is `UNKNOWN`. A caution for `COMPLIANCE_POLICY=pqc` on a
    ztunnel with the OpenSSL provider. For a public gateway, the first change
    is `tlsDefaults.ecdhCurves`.
  - `aws-elb.md`: no row for a `UDP`, `QUIC` or `TCP_QUIC` listener. A
    `TCP_UDP` listener is tested on TCP.
  - `SKILL.md` rule 1 permits `kubectl get` with the permission of the user,
    and names the file write tool for a report in a file. The README
    allowlist names `Write`, `az`, `curl`, `wrangler` and `kubectl`.
  - Report format: the `Mode` line is `hostnames-only` or a list of `gcp`,
    `aws`, `azure`, `cloudflare`, `kubernetes`, `proxies` with `+`. A
    `measured` cell can start with `log:` or `capture:`. The line "docs only"
    is for one provider and only for rows with `docs` evidence. A new fixed
    line says that each test reached one address of the hostname. It is a
    limit, not a DNS result. The "does not cover" line has no "TLS
    pass-through routes" and has "UDP and QUIC listeners". The checker, the
    fixtures and the scenarios follow.
  - `EDGE-NOT-YOURS` is P1 only if a row of that endpoint or of its origin is
    `CLASSICAL` or `NO-TLS`. If not, it is P3. Scenario S10 now agrees with
    the P1 priority of `AWS-APIGW-HTTP-API`.
  - Scripts: `install-tools.sh` writes a wrapper script for the container
    OpenSSL (a shell function did not work with `timeout`), checks that the
    package manager exists, does not install `curl`, and gives each command
    an empty stdin. `selftest.sh` sends no `-servername` for an IP address
    and offers the group of the local server in its start check.
    `check-tools.sh` does not require `curl`. `check.sh` checks
    `scripts/lab/` and uses `grep -E`. The lab scripts refuse an unknown name
    before they start, and `kubernetes.sh --rmi` removes only kind node
    images.
- Fixes after a second independent review of this branch (2026-12-05). The
  author checked each finding against a primary source or with a test.
  - Windows: the PowerShell 7 forms of `windows.md` now call `Stop-Job`.
    `Wait-Job -Timeout` alone does not stop the `openssl` process (D100,
    measured with PowerShell 7.5.0 on Linux and with PowerShell 7.6.10 on
    Windows Server 2025). `install-tools.ps1` does not count the winget code
    -1978335189 (already installed) as a failure. `windows.md`
    gives the Scoop path with `$HOME`, the `$env:NAME` form, the rule for
    one line with no `\`, and how to find the shell. `SKILL.md` sends a
    Windows shell to `windows.md` before the OpenSSL check.
    `install-tools.ps1` does not stop in strict mode when no `openssl` is on
    the `PATH`. It exits with 1 when a command fails or when a tool is
    missing and no package manager exists, and it starts the program file of
    the package manager. `lib.ps1` knows the FireDaemon directories for
    OpenSSL 4 and 3.5 (from the vendor page, not measured) and accepts a
    command name in `PQ_OPENSSL`.
  - `kubernetes.md`: the `jq` filters for ingress-nginx print only the
    snippet lines that contain `ssl_`. New commands give the container
    names of each pod, the `Gateway` objects (for
    `spec.infrastructure.parametersRef`), the backends of each `HTTPRoute`
    and the Traefik annotations and port names of each Service. Traefik uses
    TLS to a pod only for port `443`, a port name that starts with `https`,
    or the annotation `service.serversscheme` (D102). A `Backend` with
    `spec.tls` uses TLS without a `BackendTLSPolicy` (D96), and trap 11 now
    says so. The text about the third lab is correct. D101: the Envoy
    Gateway sources for the `Gateway` `parametersRef` and for the TLS fields
    of `Backend`.
  - `proxies.md` rule 7 is limited to the cases of the lab (D94 shows a
    failure in Envoy Gateway). `gcp.md` lists D98 and adds notes for `HTTP2`
    on the types that were not measured.
  - Scripts: the wrapper of `install-tools.sh` runs the container with
    `--init`, because `timeout` did not stop a container without it.
    `fallback.sh` has the correct column order in `results.tsv`, starts only
    the selected images, and exits with 1 when an origin or `curl` fails.
    `kubernetes-gaps.sh --reuse` stops when the result directory has no
    certificate. `check-tools.sh` and `check-tools.ps1` print a line for
    `wrangler`.
  - Eval kit: the checker has the rules `ADDRESS-LINE` and
    `BACKEND-PQ-CONFIG`, one new invalid fixture, and one new changed-copy
    test. The Envoy Gateway fixture cites D88, not D87.
- Fixes after the last review before the 1.0.0 release (2026-12-05). The
  fixes of 1.0.0 are in the 1.0.0 part below. The fixes of this branch:
  - `SKILL.md`: the AWS profile rule is in rule 11 again. The Kubernetes
    line has a `jq` filter for `kubectl get pods`. `hostnames-only` can read
    a provider file for its `docs` rules.
  - `scope.md`: if the user names the sources and GCP or AWS is not one of
    them, the agent does not run the scope commands of that provider.
  - `cloudflare.md`: with the requirement `["pqh"]`, a working connection is
    `PQ` only for an origin that completes test A. The requirement applies
    to TLS 1.3 only (D65). The page parameter has a rule for a URL with no
    `?`. The token form for an old `curl` needs the permission of the user.
    A new rule gives `UNKNOWN` when no test and no `tls_1_3` value exist.
  - `kubernetes.md`: the `EnvoyProxy` command has a `jq` filter. The
    evidence line names D80 to D85.
  - `azure.md`: an `Http` backend setting and an `HttpOnly` route have the
    evidence type `config`. The queries read the runtime and the image.
    These queries were not run on an Azure account.
  - `windows.md`: use PowerShell 7.3 or later for the `jq` filters. The
    test B form keeps the lines with `error` and `errno`. This form was not
    run again on Windows.
  - `cloudflare.md`, `proxies.md`, `kubernetes.md`: the text "A hop that
    fails" points to `openssl-tests.md`.
  - `install-tools.sh`: without `--yes`, the script prints the plan and
    changes nothing, also as root and with Homebrew. With an old OpenSSL
    and empty package lists, it reads the lists again before it selects the
    container fallback. Tested in `debian:12`, `debian:13` and
    `alpine:3.22` containers. Not tested on macOS.
  - `check-tools.ps1`, `lib.ps1`: a tool that exits with an error shows
    `unknown-version`, not the error line. A `.cmd` file starts with
    `cmd.exe /d /s /c`. Parsed and run with PowerShell 7.4 on Linux. Not run
    on Windows.
  - `scripts/lab/`: `--rmi` removes only the images that the run pulled. The
    Kubernetes labs check the programs before they delete a cluster. No
    full lab run was done after the change.
  - `check-report.py`, `report.md`, fixtures: each invalid fixture names its
    rule in the first line, and `check.sh` checks that rule. `P1-ROW`
    reads the name cells only and accepts an origin row for
    `EDGE-NOT-YOURS`. `ADDRESS-LINE` needs the two sentences and ignores an
    IP address endpoint. Two Cloud Run rows with one image and two
    endpoints are valid. An empty table keeps its header lines. The
    `Certificate` cell is the line of test D, for example `id-ecPublicKey`.
    11 valid and 9 invalid fixtures.

## 1.0.0 - 2026-12-05

The first public release. Its content is internal version 1.4.2 with the
corrections below. They come from a last review before the release. The new
`--query` texts and `jq` filters were tested on sample data only, not on a
cloud account.

- Secrets: `gcloud compute backend-services list`, `gcloud compute url-maps
  list`, `aws apigateway get-resources` and `aws apigatewayv2
  get-integrations` now have a filter that leaves out custom request headers
  and request parameters. The Cloud Run filter reads only the annotations
  that the rules use. Rule 2 of `SKILL.md` tells the agent to filter each
  other `describe` or `get`.
- `gcp-cloud-run.md`: the annotations of a job are in
  `spec.template.metadata.annotations`. The old path gave `null` each time.
- `gcp.md`: a target TCP proxy or a pass-through load balancer that you
  cannot test is `UNKNOWN`, not `PQ`. Forwarding rules for UDP and other
  protocols that are not TCP have no row. A forwarding rule with no target
  proxy and no backend service goes to "Not checked".
- `aws-elb.md`, `evidence.md` (D3): the `CNSA2` policies are for the
  Application Load Balancer only. `UDP`, `QUIC` and `TCP_QUIC` listeners
  have no row. A `TCP_UDP` listener uses the rule of a `TCP` listener. A new
  command gives the address of an instance target.
- `aws-cloudfront.md`: a custom origin with `match-viewer` and a cache
  behavior with `allow-all` is `NO-TLS`. A viewer policy `allow-all` gets a
  P1 line. The `--query` text reads the origin groups. D23 has the statement
  about the protocol to an S3 bucket origin.
- `aws-elb.md`, `evidence.md` (D50, D51, D52, D78): the Network Load
  Balancer is now measured. A `TLS` listener gave the same results as an
  Application Load Balancer for the client hop and for the target hop. A
  `TCP` listener is end to end. These statements have the IDs of the next
  version, so the IDs in `evidence.md` are not continuous.
- `SKILL.md`: an agent that got the skill from a URL gets the reference
  files from the same base URL and the same tag. The agent can write the
  report to a file when the user asks for it.
- `aws-lambda.md`: `AWS-LAMBDA-CRYPTO-POLICY` uses the priorities of
  `egress.md`: P1 for the internet or an unknown destination, P2 in the AWS
  network.
- `aws-apigateway.md`: the detection uses `apigatewayv2 get-domain-names`
  too. The target name of an HTTP API domain name is `ApiGatewayDomainName`.
  An API with no stage has a row with a note.
- macOS: `openssl-tests.md` and the `README.md` name `gtimeout`. The
  allowlist has `date`, and the entries for macOS.
- `README.md` and `report.md`: the "not covered" list names UDP and QUIC
  listeners. It does not name TLS pass-through routes: the skill tests the
  backend through a pass-through load balancer.
- `scripts/check.sh`: the search for evidence IDs uses `grep -owE`. The old
  pattern found no ID with the `grep` of macOS.

## Internal versions before 1.0.0

The versions below were internal. They were not published. They are kept to
show how the skill changed.

### Internal 1.4.2 - 2026-12-05

Corrections after an independent review of 1.4.1. The statements D6, D18 and
D21 were checked again on 2026-12-05. The new commands and filters were
tested on sample data only, not on a cloud account.

- `aws-elb.md`: a target that you cannot reach behind a `-PQ-` listener is
  `UNKNOWN`, not `PQ`. An offer of the load balancer does not prove the hop.
  The test of a target that you can reach uses the hybrid groups and test B.
- `aws-elb.md`: a `TCP` or `UDP` listener has the `edge-backend` status
  `N/A`. A `TCP` target group is `NO-TLS` only behind a `TLS` listener. A
  `CNSA2` listener with an `RFC9151` listener is `UNKNOWN`. Classic Load
  Balancers have a `client-edge` rule and a rule for `InstanceProtocol`.
- `gcp.md`: a target TCP proxy and a pass-through load balancer have the
  `edge-backend` status `N/A`. A regional internet NEG validates no
  certificate by default, for the two endpoint types (D18).
- `SKILL.md`, `gcp.md`, `gcp-cloud-run.md`: a project with Cloud Run jobs and
  no services now gets the egress rows. The Cloud Run commands have a `jq`
  filter that leaves out the environment variables.
- `gcp-cloud-run.md`: the HTTP 404 of an internal ingress was measured for
  `internal-and-cloud-load-balancing` only.
- `aws-apigateway.md`: `SecurityPolicy_TLS13_2025_EDGE` accepts TLS 1.3 only,
  so it does not get `TLS12-ACCEPTED`. `get-stage` has its own `--query`
  text. New rules for a VPC link of an HTTP API (D22) and for WebSocket API
  integrations.
- `aws-cloudfront.md`: `list-distributions` has a `--query` text that leaves
  out the custom origin headers. A `NO-TLS` S3 website endpoint cannot use
  `https-only` (D23). A `NO-TLS` VPC origin is P2.
- `openssl-tests.md`: fixed Homebrew paths in place of a command
  substitution, the container form of the tests, a limit for mutual TLS, and
  a note for a provider hostname that is not in the inventory.
- `egress.md`: Docker pulls an image that is not local, and
  `/etc/pki/tls/openssl.cnf` is read when `/etc/ssl/openssl.cnf` is absent.
- `report.md`: "plain HTTP that is open to clients" is no longer in the list
  of things that the skill does not cover, because the provider files give
  `NO-TLS` rows for it. VPC Lattice, AppSync, Cloud Service Mesh and the
  storage endpoints of S3 and Cloud Storage are now in that list.
- `README.md`: a warning about the secrets that read-only credentials can
  read.
- `scripts/check.sh`: checks the `Version:` line of `SKILL.md`, the version
  line of `report.md` and the heading of `CHANGELOG.md`.

### Internal 1.4.1 - 2026-12-04

Corrections after two full runs of 1.4.0, one on GCP and one on AWS.

- Priorities: P1 is only for a hop that the user can change. A classical hop
  that no setting changes is P2, with the text "Record the risk" and the
  architecture option. `AWS-APIGW-EGRESS` and `AWS-CF-ORIGIN` are now P2.
  `GCP-INTERNET-NEG` is P1 for `HTTP` and P2 for `HTTPS`.
- `egress.md`: a fact from an image or a configuration cannot give the status
  `PQ`. Rule 6 now gives `UNKNOWN` with the fact in the `Evidence` cell.
- `egress.md`: Cloud Run egress always has hop 3 rows, one row for each
  different image.
- `gcp-cloud-run.md`: one hop 1 row for each service, with all its `run.app`
  hostnames. Only the first hostname is tested.
- `SKILL.md`: read the skill files with the file read tool, do not put `|` in
  a `grep` pattern, do not print environment variables. `aws configure list`
  is permitted.
- `openssl-tests.md`: test D uses `grep -e` patterns.
- `aws-cloudfront.md`: `list-distributions` prints nothing for an account
  with no distribution.
- The path of the image of a Cloud Run job.

### Internal 1.4.0 - 2026-12-04

New services, from measurements of 2026-12-04.

- New reference files: `gcp-cloud-run.md` (Cloud Run `run.app` URLs),
  `gcp-cloud-cdn.md` (Cloud CDN cache fill), `aws-lambda.md` (Lambda function
  URLs and the calls that a function makes) and `egress.md` (the outgoing TLS
  of a workload, and how to read the TLS library of an image).
- `aws-apigateway.md`: one row for each entry point, the default `TLS_1_0`
  policy, the limits of HTTP APIs, custom domain names with a `_PQ_` policy,
  and different rules for the outgoing connection of REST APIs and HTTP APIs.
  Four new traps.
- `gcp.md`: a serverless NEG is `UNKNOWN` although its backend service shows
  `protocol: HTTP`. New data for internet NEGs. The load balancer log and the
  custom request headers cannot show the group.
- `openssl-tests.md`: the `New, TLSvX, Cipher is` line gives the version of
  the cipher. Read the negotiated version from `Protocol:` for a handshake
  that completed.
- `report.md`: a `Traps` column for hop 3, a place for notes, and the name of
  the group that completed in test A2.
- `evidence.md`: statements D10 to D21. D6 now says that it is about REST
  APIs.
- Lambda function URLs are no longer in the list of things that the skill
  does not cover.

### Internal 1.3.0 - 2026-12-04

First release as an agent skill.

- `SKILL.md` has the rules, the terms, the steps and the table of reference
  files.
- Reference files: OpenSSL tests, GCP, AWS load balancers, AWS CloudFront, AWS
  API Gateway, evidence statements and the report format.
- Claude Code plugin and marketplace manifests.
