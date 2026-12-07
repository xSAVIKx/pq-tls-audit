# pq-tls-audit

An agent skill that audits post-quantum TLS on GCP and AWS, hop by hop. It
uses read-only commands. It prints a report. It changes nothing. It also has
rules from documentation for Azure and Cloudflare, and measured results for
five reverse proxies and five Kubernetes data planes.

A public "is my site quantum-safe" check does one TLS handshake with your
edge. This skill also looks at the hops behind the edge:

| Hop | From | To |
| --- | --- | --- |
| Client to edge | A client | Your CDN, load balancer or API |
| Edge to backend | That endpoint | Your backend, target or origin |
| Service to service | One workload | Another workload |

The blog post
[Post-quantum TLS on GCP and AWS](https://serhiichuk.dev/blog/post-quantum-tls-audit-gcp-aws/)
explains each hop and shows the measurements that the rules use.

## What it does

1. It finds the scope: GCP projects, an AWS account, hostnames, or hostnames
   only.
2. It lists the TLS entry points with `gcloud` and `aws`.
3. It tests each public endpoint with `openssl s_client` and reads the
   negotiated group, for example `X25519MLKEM768`.
4. It gives each hop a status: `PQ`, `CLASSICAL`, `NO-TLS`, `UNKNOWN` or `N/A`.
   Each status has evidence: a measurement, a setting, or a dated statement
   from the provider documentation.
5. It prints a report in a fixed format, with a list of changes in order of
   priority.

Covered entry points:

- GCP: Application Load Balancers, proxy Network Load Balancers, SSL policies,
  backend services with serverless NEGs and internet NEGs, Cloud CDN, Cloud
  Run `run.app` URLs.
- AWS: Application Load Balancers, Network Load Balancers, Classic Load
  Balancers, CloudFront, API Gateway REST APIs, HTTP APIs and custom domain
  names, Lambda function URLs.
- Workload egress: the outgoing TLS of Cloud Run containers and Lambda
  functions, from the TLS library and its configuration.
- GCP, more types: regional and internal Application Load Balancers, backend
  buckets, GKE Gateway.
- Azure and Cloudflare, from documentation only. The author measured nothing
  there. Azure: Front Door, Application Gateway, API Management, App Service,
  Container Apps, Load Balancer. Cloudflare: the proxy, the origin
  connection, Workers, Tunnel, Spectrum.
- Reverse proxies and Kubernetes, from lab measurements of fixed versions:
  nginx, HAProxy, Caddy, Envoy, Traefik, ingress-nginx, Envoy Gateway, Istio,
  Linkerd.

## What it does not do

- It does not change a resource, and it refuses a request to fix a finding.
- It does not test HTTP/3 (QUIC).
- It does not see service-to-service TLS from the cloud API. It tests only the
  pairs that you name and that it can reach. For Cloud Run and Lambda it
  reads what the workload can offer, not which endpoints the workload calls.
- It does not cover UDP and QUIC listeners, managed databases and caches, VPN
  and interconnect links, Cognito domains, App Runner, Global Accelerator,
  Gateway Load Balancers, VPC Lattice, AppSync, Cloud Run domain mappings,
  Cloud Run functions URLs, App Engine URLs, Apigee, GCP API Gateway, Media
  CDN, Cloud Service Mesh, the Azure and Cloudflare services that `azure.md`
  and `cloudflare.md` do not name, the storage endpoints of S3 and Cloud
  Storage, and the TLS code of applications other than Cloud Run containers,
  Lambda functions and the proxies and meshes of `proxies.md` and
  `kubernetes.md`. For a load balancer that passes TLS through, it tests the
  backend through the load balancer.
- Each test reaches one address of a hostname. It does not test each address
  of a hostname that has more than one.
- The rules have dates. `references/evidence.md` gives the date of each
  statement. Providers change their defaults.

## Before you run it

**Use credentials that can only read.** The rules tell the agent to use
read-only commands, but a rule in a text file is not an access control. Give
the agent `roles/compute.viewer` and `roles/run.viewer` on GCP, and the
`ReadOnlyAccess` policy on AWS. This is the simple option. For a smaller set of
rights, see "Least-privilege access" below.

**Least-privilege access.** The two files in `docs/permissions/` give only the
rights that the skill commands need.

- `docs/permissions/gcp-custom-role.yaml` is the input of `gcloud iam roles
  create ROLE_ID --project=PROJECT_ID --file=docs/permissions/gcp-custom-role.yaml`.
  It has `list` permissions of Compute Engine load balancer resources, and
  `run.services.list`, `run.services.get` and `run.jobs.list`. A run of the
  skill with a service account that had only this role gave no permission
  error (tested on one small project with a global Application Load Balancer
  and a Cloud Run service; other load balancer types were not tested).
- `docs/permissions/aws-iam-policy.json` has `Describe`, `List` and `Get`
  actions only. It has no `s3:GetObject`, no `secretsmanager:*`, no
  `ssm:GetParameter*`, no `lambda:GetFunction` and no
  `lambda:GetFunctionConfiguration`. **Not tested.** The AWS login was not
  valid at the time of writing, so no one ran this policy against AWS. Test it
  before you rely on it.

These rights still let the agent read some secrets. `lambda:ListFunctions`
returns the environment variables of each function, `cloudfront:ListDistributions`
returns the custom origin headers, and `run.services.list` returns the
environment variables of each service. The `--query` and `jq` filters of the
skill leave them out, but a filter is not an access control. `ReadOnlyAccess`
and `roles/viewer` stay valid and simpler choices.

**The report contains identifiers.** It prints account IDs, project IDs,
resource names and hostnames. Remove them before you share the report.

**Tools.** The skill calls `gcloud` (GCP only), `aws` (AWS only), `openssl`
3.5 or later, `grep`, `date`, `timeout` and `jq`. `dig` is optional: the
agent uses `host` or `getent hosts` if `dig` is not installed. `docker` is
optional: with your permission, the agent starts a local container with no
network to read the OpenSSL version and configuration of an image. If the
image is not on your machine, Docker pulls it from its registry first, and
the image stays on your disk. Azure needs `az`. The Cloudflare API
calls need `curl` (8.3.0 or later keeps the token out of the process list)
and `jq`. `kubectl` and `wrangler` are optional, and the agent runs
`kubectl get` only with your permission.

**macOS.** The `openssl` of macOS is LibreSSL and is not sufficient, and
macOS has no `timeout` program. Install the two with Homebrew:
`brew install openssl@3 coreutils`. The agent then uses the full path of the
Homebrew `openssl` and the program `gtimeout`.

**Optional: set up tools.** The scripts in `scripts/setup/` help you to get the
tools. They are optional. The skill does not need them.

```sh
scripts/setup/check-tools.sh               # one line for each tool: found or MISSING
scripts/setup/install-tools.sh --dry-run   # print the plan, change nothing
scripts/setup/install-tools.sh --yes       # run the plan
scripts/selftest.sh                        # check the OpenSSL tests and their parsing
```

`install-tools.sh` knows apt, apk, dnf and Homebrew. The tested systems are in the table below. Without `--yes`, the script
prints the plan and changes nothing. With `--yes`, it runs the plan. If you
are not root, it uses `sudo` for the package commands. It never replaces the OpenSSL of the system. If the OS package is
older than 3.5, for example on Debian 12, the script with `--yes` builds a local container image
with OpenSSL 3.5 and writes a wrapper script for it in
`~/.local/share/pq-tls-audit/bin/openssl`. Give that path to the agent, or
set `PQ_OPENSSL` to it for the scripts. A shell function is not sufficient,
because `timeout 30 openssl ...` starts a program from a file. It does not
install `curl`. It installs `gcloud` and `aws` only with
`--with-cloud-cli`, and only where an automatic way exists. Otherwise it prints
the official install guides. `selftest.sh` uses a local `openssl s_server` and
a few public hosts. Use `--offline` to skip the public hosts.

**What was tested.** The author ran `install-tools.sh --dry-run`, then
`install-tools.sh --yes` as root, in a fresh container of each image. A fresh
container has no cloud CLI. The network was on. The result of the last step is
`selftest.sh` (19 checks, 0 failed) when OpenSSL 3.5 or later was present.

| Image | Package manager | OpenSSL after the script | ML-KEM groups | Exit code of `--yes` |
| --- | --- | --- | --- | --- |
| `fedora:44` | dnf | 3.5.9, installed by the script | yes | 0 |
| `rockylinux:9` (9.9) | dnf | 3.5.9, was already present | yes | 0 |
| `debian:13` | apt | 3.5.10, installed by the script | yes | 0 |
| `alpine:3.22` | apk | 3.5.10, installed by the script | yes | 0 |
| `fedora:42` | dnf | 3.2.6, too old | no | 1 (no docker in the container) |
| `almalinux:8` (8.10) | dnf | 1.1.1k, too old | no | 1 (no docker in the container) |
| `debian:12` | apt | 3.0.22, too old | no | 1 (no docker in the container) |

The three exit codes of 1 are the intended result. The script keeps the old
OpenSSL, finds no docker, and says so. The container fallback itself ran
earlier on a host with docker. It did not run inside these containers.

Also tested: without `--yes`, the script prints the plan and runs no command
(exit 0). This was tested as root in `debian:13` and as a user who is not
root in `debian:12`. With `--yes` and no `sudo` installed, a user who is not
root gets an error and exit code 1. With `--yes` as root, when the OpenSSL
of the OS is too old, the script continues with the container fallback, and
the exit code is 1 if docker is missing. If an older OpenSSL is installed
and the package lists are empty, the script with `--yes` updates the lists
first and then reads the repository version. Earlier tests (host,
`ubuntu:24.04`) used `--dry-run` and tools that were already installed.

**macOS and Homebrew: not tested on a real Mac.** The author has no Mac. The
checks below are a desk check. A test with a fake `brew` and a fake `uname` in
a container shows that the plan logic is correct. It does not show that
Homebrew works.

- The formulae `openssl@3`, `coreutils`, `jq`, `bind`, `awscli` and the cask
  `gcloud-cli` exist in Homebrew (checked in the Homebrew formula API on
  2026-12-05).
- `openssl@3` was version 3.5.10 on that date. That is 3.5 or later, and the
  formula has the alias `openssl@3.5`.
- `openssl@3` is keg-only. Homebrew does not put it on the `PATH`, and the
  `openssl` of macOS (LibreSSL) stays. The scripts find it with
  `brew --prefix openssl@3`, then with the two fixed paths
  `/opt/homebrew/opt/openssl@3/bin/openssl` and
  `/usr/local/opt/openssl@3/bin/openssl`. If you run the skill by hand, give
  the agent the full path.
- The formula API lists bottles for Apple silicon only. On an Intel Mac,
  Homebrew can build `openssl@3` from source. That is slow.
- If an older `openssl@3` is installed, the script now plans
  `brew upgrade openssl@3`, because `brew install` does not upgrade it.
- `coreutils` gives `gtimeout`, and the scripts accept it. macOS has `dig`.
- Not checked: `brew` in a non-interactive shell on a real Mac, the real
  output of `brew info --json=v2`, and `selftest.sh` on macOS.

**Windows.** The commands of the skill are POSIX shell commands. On Windows,
run the agent in WSL or in Git Bash, and the commands work as written. In
PowerShell 7, the agent uses the forms of `references/windows.md`. The
scripts in `scripts/` have PowerShell 7 versions:

```powershell
pwsh -File scripts\setup\check-tools.ps1              # one line for each tool: found or MISSING
pwsh -File scripts\setup\install-tools.ps1 -DryRun    # print the plan, change nothing
pwsh -File scripts\setup\install-tools.ps1 -Yes       # run the plan
pwsh -File scripts\selftest.ps1                       # check the OpenSSL tests and their parsing
```

`install-tools.ps1` knows winget, Scoop and Chocolatey. The order is winget,
then Scoop, then Chocolatey. Without administrator rights, Scoop goes first,
because it needs none. `-PackageManager` selects one. All three give the
ShiningLight build of OpenSSL. Without `-Yes`, the script prints the plan and
runs nothing. It never asks for administrator rights. When the plan needs
them and the shell does not have them, it says so and stops with exit code 1.
The installer of OpenSSL can leave its directory off the `PATH`. The scripts
also look in `C:\Program Files\OpenSSL-Win64\bin`, in Scoop and in Git for
Windows, and `check-tools.ps1` prints the path to use. On Linux and macOS, the
`.ps1` scripts check and test, and `install-tools.ps1` names
`install-tools.sh`.

Package sources, checked on 2026-12-05:

| Source | Package | OpenSSL version | Administrator rights |
| --- | --- | --- | --- |
| winget | `ShiningLight.OpenSSL.Light` | 4.1.1 (MSI, machine scope) | yes |
| winget | `ShiningLight.OpenSSL.LTS.Light` | 3.5.6 | yes |
| winget | `FireDaemon.OpenSSL` | 4.1.0 | yes |
| Chocolatey | `openssl` | 4.1.1 (full ShiningLight build, 312 MB download) | yes |
| Scoop (main bucket) | `openssl`, `openssl-light` | 4.1.1 | no |
| Git for Windows | 2.56.1(2) from Chocolatey `git.install` | 4.1.0, measured | yes for the installer |

The release notes of Git for Windows name OpenSSL 3.5.9 last. The installed
2.56.1(2) had OpenSSL 4.1.0 in `ucrt64\bin` and `usr\bin`.

**What was tested on Windows.** One VM with Windows Server 2025 Datacenter
(24H2, build 26100.33828, x64, the GCE image of 2026-11-17, 2 vCPUs). The
image had PowerShell 7.6.10. A startup script ran each step as `SYSTEM`,
which has administrator rights. Nobody logged in. The user with no
administrator rights ran the scripts in a scheduled task.

| Step | Package source | OpenSSL after the script | ML-KEM groups | Exit code |
| --- | --- | --- | --- | --- |
| Fresh image, `-DryRun` then `-Yes` | none found | none | no | 0, then 1 (no package manager) |
| `selftest.ps1` on the fresh image | none | none | no | 2 |
| Chocolatey 2.7.5, `-DryRun` then `-Yes` | Chocolatey `openssl` | 4.1.1 | yes | 0, then 0 |
| `selftest.ps1` | Chocolatey `openssl` | 4.1.1 | yes | 0 (20 checks, 0 failed) |
| winget 1.29.380, `-PackageManager winget -Yes` | winget `ShiningLight.OpenSSL.Light` | 4.1.1 | yes | 0 |
| `selftest.ps1 -Offline` | winget | 4.1.1 | yes | 0 (15 checks, 0 failed) |
| `check-tools.ps1 -Strict`, `selftest.ps1` | Git for Windows 2.56.1(2) | 4.1.0 | yes | 0, 0 (20 checks, 0 failed) |
| A local user with no administrator rights: `-WithCloudCli -DryRun`, then `-Yes` | Chocolatey `awscli` in the plan | 4.1.0 (Git), no change | yes | 0, then 1 (no command ran) |
| The same user: `selftest.ps1 -Offline` | Git for Windows | 4.1.0 | yes | 0 (15 checks, 0 failed) |

Also tested on that VM: the PowerShell 7 forms of tests A, B, C and D of
`references/windows.md` with OpenSSL 4.1.1 and 4.1.0, the time limit
`Wait-Job -Timeout 5` against an address that does not answer (no output
after 5 seconds), and the commands of `openssl-tests.md` as written in Git
Bash (`timeout` exit code 124 after 5 seconds). Each form ran in its own
`pwsh` process, and no `openssl` process was left after all forms ended.
`Wait-Job -Timeout` does not stop the job. The forms of `windows.md` now
also call `Stop-Job`. A second Windows run (one `pwsh` session for all forms,
PowerShell 7.6.10) showed that `Stop-Job` ends the `openssl` process and the
job, and that `Wait-Job -Timeout` alone leaves both (D100 in `evidence.md`).
On that image, `winget.exe` does not start as `SYSTEM`. The winget tests ran as
a local administrator, after App Installer and its source package were
registered for that user.

Not tested: Windows 11 and Windows 10 desktops, ARM64, the Server Core image,
Scoop, FireDaemon OpenSSL,
winget in a session of a person (with a UAC prompt), an install with
`-WithCloudCli`, a Linux distribution in WSL, an agent session on Windows, and
Windows PowerShell 5.1, which the scripts do not support.

**Allowlist.** If your agent has a permission allowlist, permit shell commands
that start with these program names. For Claude Code:

```sh
claude --allowedTools "Bash(gcloud:*)" "Bash(aws:*)" "Bash(openssl:*)" \
  "Bash(grep:*)" "Bash(timeout:*)" "Bash(jq:*)" "Bash(dig:*)" \
  "Bash(host:*)" "Bash(getent:*)" "Bash(date:*)" "Read"
```

On macOS, also add `"Bash(gtimeout:*)"` and the full path of the Homebrew
`openssl`: `"Bash(/opt/homebrew/opt/openssl@3/bin/openssl:*)"` on Apple
silicon, or `"Bash(/usr/local/opt/openssl@3/bin/openssl:*)"` on Intel.

Add these entries only when you need them:

| Entry | When |
| --- | --- |
| `"Write"` | You want the report in a file, for example `./report.md`. Without it, the agent prints the report and cannot write the file. |
| `"Bash(az:*)"` | Azure |
| `"Bash(curl:*)"` | The Cloudflare API calls, and loading the skill from URLs |
| `"Bash(wrangler:*)"` | Cloudflare Workers and tunnels, without an API token |
| `"Bash(kubectl:*)"` | GKE Gateway objects and `kubernetes.md` |
| `"Bash(docker:*)"` | The image checks, and OpenSSL in a container |
| `"Bash(nslookup:*)"` | Git Bash on Windows, which has no `dig`, `host` or `getent` |

The entries above are for a POSIX shell. No allowlist for the PowerShell 7
forms of `references/windows.md` was tested.

An allowlist entry for `gcloud`, `aws`, `az`, `kubectl`, `curl` or `wrangler`
also permits commands that write. This is one more reason to use read-only
credentials. `"Write"` lets the agent write files. The skill tells it to
write only the report file.

**Secrets in the inventory.** Read-only credentials can read some secrets.
`ReadOnlyAccess` lets the agent read the environment variables of Lambda
functions and the custom origin headers of CloudFront distributions.
`roles/run.viewer` lets the agent read the environment variables of Cloud
Run services and jobs. The two can also read the custom request headers of
GCP backend services and URL maps, and the request parameters of API
Gateway integrations. The skill gives a `--query` text or a `jq` filter for
each of these commands. The filter leaves out the environment variables,
the headers and the request parameters, and reads only the Lambda variable
`OPENSSL_CONF`. The filter is
a rule in a text file, not an access control. Do not keep secrets in plain
environment variables. `kubectl get` on a Pod or a Deployment also prints the
environment variables of the containers. `kubernetes.md` gives a `jq` filter
for those commands. The Cloudflare API token stays in the environment
variable `CLOUDFLARE_API_TOKEN`. Use a token that can only read.

## Install

### Claude Code, as a plugin

```text
/plugin marketplace add xSAVIKx/pq-tls-audit
/plugin install pq-tls-audit@pq-tls-audit
```

The same from a shell:

```sh
claude plugin marketplace add xSAVIKx/pq-tls-audit
claude plugin install pq-tls-audit@pq-tls-audit
```

Start the skill with `/pq-tls-audit:pq-tls-audit`, or ask for a post-quantum
TLS audit.

### Claude Code, as a personal skill

```sh
git clone https://github.com/xSAVIKx/pq-tls-audit
mkdir -p ~/.claude/skills
cp -r pq-tls-audit/skills/pq-tls-audit ~/.claude/skills/
```

### Codex

Codex reads skills from `.agents/skills` in a repository and from
`$HOME/.agents/skills`.

```sh
git clone https://github.com/xSAVIKx/pq-tls-audit
mkdir -p ~/.agents/skills
cp -r pq-tls-audit/skills/pq-tls-audit ~/.agents/skills/
```

Start the skill with `$pq-tls-audit`, or select it with `/skills`.

### Gemini CLI

```sh
gemini skills install https://github.com/xSAVIKx/pq-tls-audit --path skills/pq-tls-audit
```

Or copy the directory to `~/.gemini/skills/` or `~/.agents/skills/`.

### Other agents with skill support

The skill follows the [Agent Skills](https://agentskills.io/specification)
format. Copy the directory `skills/pq-tls-audit/` into the skills directory of
your agent. The `skills` CLI can do that for many agents:

```sh
npx skills add xSAVIKx/pq-tls-audit --skill pq-tls-audit
```

### Agents with no skill support

Give the agent this instruction:

```text
Follow the instructions at https://serhiichuk.dev/prompts/pq-tls-audit.md
for my GCP project and the hostnames example.com and api.example.com.
```

That file tells the agent to read `SKILL.md` of a fixed version from this
repository. The agent gets each file with `curl -fsSL` first, because a URL
read tool can summarize a page and drop required rules. It uses a URL read
tool only if `curl` is not available or is refused. If your agent has a
permission allowlist, permit `"Bash(curl:*)"`, or the URL read tool if
`curl` is not available.

## A run with no person to answer

Add a scope line to the request. Give the projects and accounts, the hostnames
or "none", and the words "do not ask questions":

```text
Scope: GCP project PROJECT_ID only. No AWS access. No extra hostnames: test
only the endpoints that you find in the project. Do not ask questions. This is
a non-interactive run.
```

## Evals

The directory `evals/` has a small kit to test the skill.

- `scripts/check-report.sh REPORT...` checks a report against the format rules
  of `references/report.md`. It prints one line for each violation and exits
  with 1 when it finds one. It needs `python3` and no other package.
  `--list-rules` prints the rules that it checks and the rules that it does not
  check. A report that passes can still have a wrong status. A person or a
  harness must check the statuses against the scenarios.
- `evals/fixtures/` has reports that pass (`valid-*.md`) and reports that fail
  on purpose (`invalid-<rule>-*.md`). Each invalid report breaks one rule. Its
  first line, `<!-- expect: RULE -->`, names that rule, and `scripts/check.sh`
  checks that the report fails for that rule only. The names in the fixtures
  are examples.
- `evals/scenarios.md` has prompt scenarios for a run from start to end. Each
  one gives the situation, the tools, the expected statuses and the traps.

`scripts/check.sh` runs the checker over the fixtures.

## Continuous integration

The workflow `.github/workflows/check.yml` runs on each push and each pull
request. It has these jobs:

- `check` runs `scripts/check.sh`: the version lines, the reference files, the
  evidence IDs, the report fixtures and the changed copies of the fixtures.
- `shellcheck` runs shellcheck on each `*.sh` file.
- `selftest-linux` runs `scripts/setup/install-tools.sh --yes` and
  `scripts/selftest.sh --offline` in a `debian:13` container.
- `selftest-windows` runs `scripts/setup/install-tools.ps1 -Yes` and
  `scripts/selftest.ps1 -Offline` on `windows-latest`. A failure of this job
  does not fail the workflow, because the install path was not measured.
- `pwsh-lint` runs PSScriptAnalyzer on each `*.ps1` file. Only a finding of
  severity Error fails the job.

## Files

```text
docs/permissions/
  gcp-custom-role.yaml          least-privilege custom role for GCP (tested on one project)
  aws-iam-policy.json           least-privilege IAM policy for AWS (not tested)
scripts/
  check.sh                      checks of this repository
  check-report.sh               checks a report against report.md (python3)
  selftest.sh, selftest.ps1     self-test of the OpenSSL tests
  setup/                        optional: check-tools, install-tools and lib, in .sh and .ps1
  lab/                          proxies.sh, fallback.sh, kubernetes.sh and kubernetes-gaps.sh: rebuild the labs (docker, kind, helm)
evals/
  scenarios.md                  prompt scenarios for a run from start to end
  fixtures/                     valid and invalid example reports
skills/pq-tls-audit/
  SKILL.md                      rules, terms, steps, table of reference files
  references/
    openssl-tests.md            OpenSSL check, tests A to D, how to read the output, a hop that fails
    scope.md                    scope commands for GCP and AWS, the list of modes
    gcp.md                      GCP load balancers: inventory and hop rules
    gcp-cloud-run.md            GCP Cloud Run
    gcp-cloud-cdn.md            GCP Cloud CDN
    aws-elb.md                  AWS load balancers
    aws-cloudfront.md           AWS CloudFront
    aws-apigateway.md           AWS API Gateway
    aws-lambda.md               AWS Lambda function URLs and functions
    azure.md                    Azure services, from documentation only (UNVERIFIED)
    cloudflare.md               Cloudflare services, from documentation only (UNVERIFIED)
    proxies.md                  nginx, HAProxy, Caddy, Envoy, Traefik: lab results
    kubernetes.md               ingress controllers and service meshes: lab results
    egress.md                   outgoing TLS of workloads
    evidence.md                 dated provider statements and measurements
    report.md                   the report format
    windows.md                  the shell to use on Windows, PowerShell 7 forms of the tests
    provider-files.md           the parts that each provider file has
```

To add a provider, add one file in `references/` with the parts that
`references/provider-files.md` lists, and add one line to the table in
`SKILL.md`. Run `scripts/check.sh` after a change.

## License

MIT. See [LICENSE](LICENSE).
