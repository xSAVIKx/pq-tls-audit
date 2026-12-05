# pq-tls-audit

An agent skill that audits post-quantum TLS on GCP and AWS, hop by hop. It
uses read-only commands. It prints a report. It changes nothing.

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

## What it does not do

- It does not change a resource, and it refuses a request to fix a finding.
- It does not test HTTP/3 (QUIC).
- It does not see service-to-service TLS from the cloud API. It tests only the
  pairs that you name and that it can reach. For Cloud Run and Lambda it
  reads what the workload can offer, not which endpoints the workload calls.
- It does not cover managed databases and caches, VPN and interconnect links,
  Cognito domains, App Runner, Global Accelerator, Gateway Load Balancers,
  VPC Lattice, AppSync, Cloud Run domain mappings, Cloud Run functions URLs,
  App Engine URLs, Apigee, GCP API Gateway, Media CDN, Cloud Service Mesh,
  the storage endpoints of S3 and Cloud Storage, the TLS libraries of
  workloads other than Cloud Run and Lambda, and TLS pass-through routes.
- The rules have dates. `references/evidence.md` gives the date of each
  statement. Providers change their defaults.

## Before you run it

**Use credentials that can only read.** The rules tell the agent to use
read-only commands, but a rule in a text file is not an access control. Give
the agent `roles/compute.viewer` and `roles/run.viewer` on GCP, and the
`ReadOnlyAccess` policy on AWS.

**The report contains identifiers.** It prints account IDs, project IDs,
resource names and hostnames. Remove them before you share the report.

**Tools.** The skill calls `gcloud` (GCP only), `aws` (AWS only), `openssl`
3.5 or later, `grep`, `timeout` and `jq`. `dig` is optional: the agent uses
`host` or `getent hosts` if `dig` is not installed. The `openssl` of macOS is
LibreSSL and is not sufficient. `docker` is optional: with your permission,
the agent starts a local container with no network to read the OpenSSL
version and configuration of an image.

**Optional: set up tools.** The scripts in `scripts/setup/` help you to get the
tools. They are optional. The skill does not need them.

```sh
scripts/setup/check-tools.sh               # one line for each tool: found or MISSING
scripts/setup/install-tools.sh --dry-run   # print the plan, change nothing
scripts/setup/install-tools.sh             # run the plan
scripts/selftest.sh                        # check the OpenSSL tests and their parsing
```

`install-tools.sh` knows apt, apk, dnf and Homebrew. If you are not root, it
prints the commands and stops. Add `--yes` to run them with `sudo`. It never
replaces the OpenSSL of the system. If the OS package is older than 3.5, for
example on Debian 12, it builds a local container image with OpenSSL 3.5 and
prints a shell function that uses it. It installs `gcloud` and `aws` only with
`--with-cloud-cli`, and only where an automatic way exists. Otherwise it prints
the official install guides. `selftest.sh` uses a local `openssl s_server` and
a few public hosts. Use `--offline` to skip the public hosts.

**Allowlist.** If your agent has a permission allowlist, permit shell commands
that start with these program names. For Claude Code:

```sh
claude --allowedTools "Bash(gcloud:*)" "Bash(aws:*)" "Bash(openssl:*)" \
  "Bash(grep:*)" "Bash(timeout:*)" "Bash(jq:*)" "Bash(dig:*)" \
  "Bash(host:*)" "Bash(getent:*)" "Read"
```

An allowlist entry for `gcloud` or `aws` also permits commands that write.
This is one more reason to use read-only credentials. Add `"Bash(docker:*)"`
only if you want the image checks.

**Secrets in the inventory.** Read-only credentials can read some secrets.
`ReadOnlyAccess` lets the agent read the environment variables of Lambda
functions and the custom origin headers of CloudFront distributions.
`roles/run.viewer` lets the agent read the environment variables of Cloud
Run services and jobs. The skill gives a `--query` text or a `jq` filter for
each of these commands. The filter leaves out the environment variables and
the headers, and reads only the Lambda variable `OPENSSL_CONF`. The filter is
a rule in a text file, not an access control. Do not keep secrets in plain
environment variables.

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
repository.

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
  on purpose (`invalid-<rule>-*.md`). Each invalid report breaks one rule. The
  names in the fixtures are examples.
- `evals/scenarios.md` has prompt scenarios for a run from start to end. Each
  one gives the situation, the tools, the expected statuses and the traps.

`scripts/check.sh` runs the checker over the fixtures.

## Files

```text
scripts/
  check.sh                      checks of this repository
  check-report.sh               checks a report against report.md (python3)
  selftest.sh                   self-test of the OpenSSL tests
  setup/                        optional: check-tools.sh, install-tools.sh, lib.sh
evals/
  scenarios.md                  prompt scenarios for a run from start to end
  fixtures/                     valid and invalid example reports
skills/pq-tls-audit/
  SKILL.md                      rules, terms, steps, table of reference files
  references/
    openssl-tests.md            OpenSSL check, tests A to D, how to read the output
    gcp.md                      GCP load balancers: inventory and hop rules
    gcp-cloud-run.md            GCP Cloud Run
    gcp-cloud-cdn.md            GCP Cloud CDN
    aws-elb.md                  AWS load balancers
    aws-cloudfront.md           AWS CloudFront
    aws-apigateway.md           AWS API Gateway
    aws-lambda.md               AWS Lambda function URLs and functions
    azure.md                    Azure services, from documentation only (UNVERIFIED)
    cloudflare.md               Cloudflare services, from documentation only (UNVERIFIED)
    egress.md                   outgoing TLS of workloads
    evidence.md                 dated provider statements and measurements
    report.md                   the report format
```

To add a provider, add one file in `references/` with the parts that
`SKILL.md` lists under "Provider files", and add one line to the table in
`SKILL.md`. Run `scripts/check.sh` after a change.

## License

MIT. See [LICENSE](LICENSE).
