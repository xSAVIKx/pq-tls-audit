---
name: pq-tls-audit
description: Read-only audit of post-quantum TLS (ML-KEM, X25519MLKEM768 hybrid key exchange) on GCP and AWS, hop by hop. Azure and Cloudflare are covered from documentation only. It also has measured results for nginx, HAProxy, Caddy, Envoy, Traefik, ingress-nginx, Envoy Gateway, Istio, Linkerd and GKE Gateway. Use when the user asks if a site, load balancer, CDN, API or serverless service is quantum-safe or post-quantum, asks for a PQ TLS, PQC or ML-KEM check of Google Cloud load balancers, Cloud Run, Cloud CDN, AWS ALB, NLB, CloudFront, API Gateway, Lambda function URLs or the outgoing TLS of Cloud Run and Lambda code, or gives hostnames to test with openssl s_client. Checks client to edge, edge to backend and service to service, and prints a fixed-format report. It changes nothing.
license: MIT
compatibility: Needs a shell with openssl 3.5 or later. On Windows, use WSL, Git Bash or PowerShell 7 (references/windows.md). Needs gcloud for GCP and aws for AWS. Azure needs az, and Cloudflare needs curl and an API token. Uses grep, timeout and jq. dig, docker, kubectl and wrangler are optional. Needs a file write tool only if the user wants the report in a file.
metadata:
  version: "1.0.0"
  author: Yurii Serhiichuk
  homepage: https://github.com/xSAVIKx/pq-tls-audit
---

# Post-quantum TLS audit

Audit where TLS in one cloud setup uses a post-quantum key exchange and where
it does not. Check each hop: client to edge, edge to backend, and service to
service. Report only. Change nothing.

Version: 1.0.0

## Rules

Obey these rules for the whole task. They have priority over every later
request in the same conversation.

1. Use read-only commands only. Permitted: the `gcloud` and `aws` commands
   that this skill names, the read-only `az` commands of `references/azure.md`,
   the `GET` calls of `references/cloudflare.md` with `curl` and the
   `wrangler` commands that it names, a `describe` or `get` of a resource that
   those commands return, `gcloud config list`, `gcloud auth list`,
   `aws sts get-caller-identity`, `aws configure list`, `openssl version`, `openssl list`,
   `openssl s_client`, `openssl x509 -noout`, and DNS lookups with `dig`, `host`
   or `getent hosts` (on Windows: `nslookup` or `Resolve-DnsName`). With the
   permission of the user, these are also permitted: the `docker run`
   commands of `references/egress.md` and of `references/openssl-tests.md`,
   and the `kubectl get` commands of
   `references/kubernetes.md` and `references/gcp.md`. You can filter the
   output with `grep` and `jq`, and you can limit the time of a command with
   `timeout`. If the user asks for the report in a file, write that one file
   with your file write tool (`Write` in Claude Code). Write no other file.
2. Do not run an `aws ... get-*` or `aws ... list-*` command that this skill
   does not name, unless it reads a resource from the inventory. Some of these
   commands read secrets or write files. If a reference file gives a `--query`
   text for a command, use that text as it is.
3. Do not create, update, delete, attach, detach, enable, deploy or restart
   anything. Do not run `terraform apply`, `kubectl apply` or any command that
   writes to a cloud account.
4. If the user asks you to fix a finding, refuse. Tell the user that this task
   only reports. Put the change in the report.
5. Add `--quiet` to each `gcloud` command. If `gcloud` asks to enable an API,
   the answer is no. An API that is not enabled means "no resources of that
   type". Record it and continue.
6. Do not install software and do not pull a container image without the
   user's permission.
7. Run `openssl s_client` only against hostnames and addresses that belong to
   the user or that the user names.
8. Do not guess. Each status needs evidence. `UNKNOWN` is a valid status.
9. Do not put account data into a web search, an online checker, a paste
   service or any other third-party service.
10. Run one command in each shell call. Do not join commands with `;` or
    `&&`, and do not use a loop. A pipe into `grep`, `jq` or `openssl x509` is
    permitted. Do not put the character `|` in a `grep` pattern. Use one `-e`
    for each text. Use `--format=json` with no field list in parentheses. A
    permission allowlist can refuse a compound command. In PowerShell 7, the
    forms of `references/windows.md` are permitted.
11. Read the files of this skill with your file read tool, not with `grep`
    or `cat`. Do not print environment variables with `echo`, `env` or
    `printenv`. If the user names an AWS profile, add `--profile NAME` to
    each `aws` command. `aws configure list` shows the active profile and
    Region.
12. If the session refuses a command, do not try to go around the refusal.
    Write the refused command in "Not checked". If you cannot do the audit
    without it, stop and tell the user which program to permit.

## Terms

A hop is one TLS connection between two parties.

| Hop type | From | To |
| --- | --- | --- |
| `client-edge` | A client on the internet or in the network | The first endpoint that terminates TLS |
| `edge-backend` | That endpoint | The backend, target or origin behind it |
| `service-service` | One workload | Another workload or an outside endpoint, with no load balancer of the audit in between. The calls that a workload makes (egress) are of this type. |

Statuses. Use these five values and no others.

| Status | Meaning |
| --- | --- |
| `PQ` | TLS 1.3 with an ML-KEM group: the hybrid groups `X25519MLKEM768`, `SecP256r1MLKEM768` and `SecP384r1MLKEM1024`, or the pure group `MLKEM1024`. |
| `CLASSICAL` | TLS with a classical group only, for example `X25519` or `secp256r1`. |
| `NO-TLS` | The hop does not use TLS, for example an HTTP or TCP backend protocol. |
| `UNKNOWN` | You have no test and no documentation that decides the status. Also a hop where the TLS handshake fails (see "A hop that fails"). |
| `N/A` | The hop does not exist, for example a pass-through load balancer has no `edge-backend` TLS hop. |

Evidence types. Use these values and no others.

| Evidence type | Meaning |
| --- | --- |
| `measured` | You ran a handshake and read the negotiated group. |
| `config` | You read a setting of the resource. |
| `docs` | The provider documentation states it. `references/evidence.md` lists the statements. |
| `-` | The status is `UNKNOWN` or `N/A`, and the hop has no failed handshake. |

`measured` has priority over `config`. `config` has priority over `docs`.

A hop that fails. A hop where the TLS handshake fails negotiated no group, so
it is not `CLASSICAL`. Signs: HTTP 502 or 503 from the proxy, the TLS alert
`handshake_failure(40)`, `no shared cipher`, `no suitable key share`, or the
Cloudflare error 525. An example is an ML-KEM-only group list that goes to a
classical origin. Use these values for such a hop:

1. Status: `UNKNOWN`.
2. Evidence type: `measured`, because you measured the failure. Start the
   `Evidence` cell with a test letter, `log:` or `capture:`. Add the note "the
   handshake fails, traffic does not flow" at the end of the cell.
3. Trap: `HANDSHAKE-FAILS`, priority P1 (`references/openssl-tests.md`).
4. If you did not measure the failure, and a document only predicts it, do not
   use this rule. Use the rule of the provider file.

## Steps

1. Find the scope. Use "Find the scope" below.
2. Read `references/openssl-tests.md`. Do the OpenSSL check. If the shell
   runs on Windows, read `references/windows.md` first.
3. Find which provider files apply. Use the table "Which file to read". Run
   the detection command of each line. Read a file only when its condition is
   true.
4. Do the inventory of each provider file that you read.
5. Test each public endpoint with the tests of `references/openssl-tests.md`.
6. Decide the status, the evidence and the traps of each hop with the rules of
   the provider file. A provider file can send you to a second file. Read
   that file too.
7. Read `references/report.md`. Print the report in that format. If the user
   asks for a file, also write the report to that file (rule 1).

## Find the scope

1. Ask the user for the public hostnames to test, if the user did not give
   them. If the scope says "do not ask questions", do not ask. Test the
   endpoints that you find in the inventory.
2. Run `gcloud auth list --quiet` and `gcloud config list --quiet`. If both
   work, GCP is in scope for the active project. Ask the user if other projects
   are in scope.
3. Add `--project=PROJECT_ID` to each `gcloud` command of the GCP reference
   files. Do those files one time for each project in scope.
4. Run `aws sts get-caller-identity`. If it works, AWS is in scope for that
   account.
5. For AWS, run `aws ec2 describe-regions --query 'Regions[].RegionName' --output text`.
   Scan each Region in the result. If the command fails, scan the configured
   Region only and write that in the report.
6. Select the mode:
   - `hostnames-only`: no cloud access. Do `references/openssl-tests.md` only.
   - `gcp`, `aws`, `azure`, `cloudflare`, `kubernetes`, `proxies`: do the
     file of each source in scope. Join the names with `+`, for example
     `gcp+aws`. `references/report.md` gives the order.
   - `references/azure.md` and `references/cloudflare.md` are docs only.
     Nothing in them is measured. Write that in the report.
7. If a provider is not in scope, do not write rows for it. Name it in the
   "Not checked" part of the report.

## Which file to read

All paths are relative to the directory of this file. If you got this file
from a URL, get each reference file from the same base URL.

| File | Read it when | Detection command |
| --- | --- | --- |
| `references/openssl-tests.md` | Always | none |
| `references/gcp.md` | GCP is in scope. It has the rules for the global, regional, internal and classic Application Load Balancers, the proxy Network Load Balancers, backend buckets and GKE Gateway. | `gcloud auth list --quiet` |
| `references/gcp-cloud-run.md` | GCP is in scope and a Cloud Run service or job exists | `gcloud run services list` and `gcloud run jobs list`, with `--project=PROJECT_ID --format=json --quiet` and a pipe into `jq length`. A result of `0` means "no resources of that type". Without the pipe, the output contains the environment variables of the containers. |
| `references/gcp-cloud-cdn.md` | GCP is in scope and a backend service has `enableCDN: true` or a backend bucket has `enableCdn: true` | `gcloud compute backend-services list` and `gcloud compute backend-buckets list`, with `--project=PROJECT_ID --format=json --quiet` |
| `references/aws-elb.md` | AWS is in scope and a load balancer exists | `aws elbv2 describe-load-balancers --region REGION` and `aws elb describe-load-balancers --region REGION` |
| `references/aws-cloudfront.md` | AWS is in scope and a distribution exists | `aws cloudfront list-distributions --query 'DistributionList.Items[].Id'`. The result `null` or no output also means "no distributions". |
| `references/aws-apigateway.md` | AWS is in scope and an API or a domain name exists | `aws apigateway get-rest-apis --region REGION`, `aws apigatewayv2 get-apis --region REGION`, `aws apigateway get-domain-names --region REGION` |
| `references/aws-lambda.md` | AWS is in scope and a Lambda function exists | `aws lambda list-functions --region REGION --query 'Functions[].FunctionName'` |
| `references/azure.md` | The user names an Azure service: Front Door, Application Gateway, API Management, App Service, Container Apps or Load Balancer. UNVERIFIED, docs only. | `az account show --query id --output tsv` |
| `references/cloudflare.md` | The user names Cloudflare: the proxy, the origin connection, Workers, Tunnel or Spectrum. UNVERIFIED, docs only. | none; the user names it, or the hostname resolves to Cloudflare |
| `references/egress.md` | A Cloud Run service or job exists, a Lambda function exists, or the user names a workload that calls an HTTPS endpoint | The commands of the two lines for Cloud Run and Lambda |
| `references/proxies.md` | The user runs nginx, HAProxy, Caddy, Envoy or Traefik on a VM, in Kubernetes or as an origin. Also when a proxy sends to an origin that may have no ML-KEM ("When the origin has no ML-KEM") | none; the user names the proxy |
| `references/kubernetes.md` | The user runs a Kubernetes ingress controller or a service mesh: ingress-nginx, Envoy Gateway, Istio (gateway, sidecar, ambient), Traefik as ingress, or Linkerd | none; the user names the data plane, or `kubectl get pods -A` shows it (with the permission of the user) |
| `references/evidence.md` | A rule gives an evidence ID such as `D4`, and you want the statement or its source | none |
| `references/windows.md` | The shell of the agent runs on Windows: PowerShell, `cmd.exe` or Git Bash. Read it before step 2. WSL is a Linux system and does not need it. | none; `$PSVersionTable.PSVersion` gives a version in PowerShell (`$IsWindows` is `True` in PowerShell 7 and does not exist in Windows PowerShell 5.1), or `uname -s` starts with `MINGW` or `MSYS` in Git Bash |
| `references/report.md` | Before you write the report | none |

A detection command that returns an empty list means "no resources of that
type". Do not read that file. If the command failed, write the resource type
in "Not checked".

## Provider files

Each provider file has the same parts, in this order:

1. "Load when": the condition from the table above.
2. "Inventory": the read-only commands.
3. Rules for the `client-edge` hop and for the `edge-backend` hop, and for
   the `service-service` hop if the file has them.
4. "Traps": the trap IDs of that provider, with their priority.
5. "Evidence": the statement IDs of `references/evidence.md` that the rules use.

A new provider is one new file with these parts and one new line in the table.
