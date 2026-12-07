# Scope

Load when: the user did not limit the audit to hostnames. Do these steps
after step 1 of "Find the scope" in `SKILL.md`. They find the GCP projects,
the AWS account and its Regions, and they select the mode.

## Find the cloud scope

If the user names the sources of the audit, and GCP is not one of them, do
not run the commands of steps 1 and 2. If AWS is not one of them, do not run
the commands of steps 3 to 5. Examples: an audit of one Kubernetes cluster,
of a proxy configuration file, of Azure or of Cloudflare. A cloud account
that the shell can reach is not in scope for that reason only. Name the
provider in "Not checked".

1. Run `gcloud auth list --quiet` and `gcloud config list --quiet`. If both
   work, GCP is in scope for the active project. Ask the user if other projects
   are in scope.
2. Add `--project=PROJECT_ID` to each `gcloud` command of the GCP reference
   files. Do those files one time for each project in scope.
3. Run `aws sts get-caller-identity`. If it works, AWS is in scope for that
   account.
4. For AWS, run `aws ec2 describe-regions --query 'Regions[].RegionName' --output text`.
   Scan each Region in the result. If the command fails, scan the configured
   Region only and write that in the report.
5. If the user names an AWS profile, add `--profile NAME` to each `aws`
   command. `aws configure list` shows the active profile and Region.

## Select the mode

- `hostnames-only`: no cloud access. Do `references/openssl-tests.md`. Read a
  provider file only when that file sends you to its `docs` rules.
- `gcp`, `aws`, `azure`, `cloudflare`, `kubernetes`, `proxies`: do the
  file of each source in scope. Join the names with `+`, for example
  `gcp+aws`. `references/report.md` gives the order.
- `references/azure.md` and `references/cloudflare.md` are docs only.
  Nothing in them is measured. Write that in the report.
