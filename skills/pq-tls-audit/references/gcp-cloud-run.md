# GCP: Cloud Run

Load when: `gcloud run services list` returns a service, or `gcloud run jobs
list` returns a job.

Run each command with `--project=PROJECT_ID --format=json --quiet`. If the
Cloud Run API is not enabled, the project has no services and no jobs.

## Inventory

Caution: the full output of `gcloud run services list`, `gcloud run services
describe` and `gcloud run jobs list` contains the environment variables of
each container. They can hold secrets. Pipe each command into the `jq` filter
below. Use the filter as it is. The filter reads only the annotations that
the rules of this file use. An annotation that is not set shows `null`.

1. `gcloud run services list`, with this pipe. It lists the services of all
   regions.

   ```sh
   gcloud run services list --project=PROJECT_ID --format=json --quiet | jq 'map({name: .metadata.name, region: .metadata.labels["cloud.googleapis.com/location"], annotations: (.metadata.annotations // {} | {"run.googleapis.com/urls", "run.googleapis.com/ingress", "run.googleapis.com/default-url-disabled"}), templateAnnotations: (.spec.template.metadata.annotations // {} | {"run.googleapis.com/vpc-access-connector", "run.googleapis.com/vpc-access-egress"}), images: [.spec.template.spec.containers[]?.image], url: .status.url})'
   ```

2. `gcloud run jobs list`, with this pipe. Jobs have no URL. Use them for
   `egress.md` only.

   ```sh
   gcloud run jobs list --project=PROJECT_ID --format=json --quiet | jq 'map({name: .metadata.name, region: .metadata.labels["cloud.googleapis.com/location"], templateAnnotations: (.spec.template.metadata.annotations // {} | {"run.googleapis.com/vpc-access-connector", "run.googleapis.com/vpc-access-egress"}), images: [.spec.template.spec.template.spec.containers[]?.image]})'
   ```

3. `gcloud run services describe SERVICE --region=REGION`, only if you need a
   field that command 1 does not show. Add a pipe into `jq` with a filter
   that names that field. Do not print `env`.

If a project has jobs and no services, write no `client-edge` rows and no
`edge-backend` rows from this file. Write the hop 3 rows of `egress.md`.

Read these fields of each service:

- The annotation `run.googleapis.com/urls` (in `annotations`): a JSON list of the `run.app`
  URLs. A service usually has two: `NAME-PROJECT_NUMBER.REGION.run.app` and
  `NAME-HASH.a.run.app`. `status.url` (`url`) is one of them.
- The annotation `run.googleapis.com/ingress`: `all`, `internal` or
  `internal-and-cloud-load-balancing`.
- The annotation `run.googleapis.com/default-url-disabled`: `true` means that
  the service has no `run.app` entry point.
- `spec.template.spec.containers[].image` (`images`): the image, for
  `egress.md`. For a job, the path is
  `spec.template.spec.template.spec.containers[].image`. The annotations of
  a job are in `spec.template.metadata.annotations`. The task template
  below it has no metadata.

A service that is the backend of a serverless NEG is also behind a load
balancer. `gcp.md` gives the rows of that load balancer.

## Rules for the `client-edge` hop

1. Each service is one entry point, unless the default URL is disabled.
   Write one row for each service, not one row for each URL. In the
   `Endpoint` cell, write all the hostnames of `run.googleapis.com/urls`,
   with a comma between them. Test only the first hostname of the sorted
   list. The two URL forms of a service gave the same results in a test run.
   If the annotation is absent, use `status.url`. A `run.app` URL is a Google
   endpoint of the project. Do not add the trap `EDGE-NOT-YOURS`.
2. The result of `openssl-tests.md` decides the status. A `run.app` URL
   negotiated `X25519MLKEM768` with no setting (D14).
3. A `run.app` endpoint accepts `X25519MLKEM768` and pure `MLKEM1024`. It
   refuses `SecP256r1MLKEM768` and `SecP384r1MLKEM1024` (D14). If test A2
   completes, it completes with `MLKEM1024`.
4. Ingress is `internal` or `internal-and-cloud-load-balancing`: test the URL
   and write the row. With `internal-and-cloud-load-balancing`, the TLS
   handshake completed and was post-quantum, and the HTTP response was 404
   (D14). The documentation says that requests from the internet do not
   reach the service with these two values (D21). Add the note "ingress
   `VALUE`: this URL serves no application traffic from the internet". For
   `internal`, also add the note "measured for
   `internal-and-cloud-load-balancing` only". Do not write a line in "What to
   change" for this row.
5. If you cannot run the tests, the status is `PQ`, evidence type `docs`,
   evidence `D14`. Add the note "a measurement in one region".
6. If test C completes, add the trap `TLS12-ACCEPTED`. A `run.app` endpoint
   has no TLS setting. In "What to change", write "to refuse TLS 1.2, put an
   Application Load Balancer with an SSL policy in front, and set the ingress
   to `internal-and-cloud-load-balancing`".
7. This file does not cover Cloud Run domain mappings.

## Rules for the `edge-backend` hop

1. `run.app` to the container: Google terminates TLS. The container receives
   plain HTTP in the Google infrastructure. Status `UNKNOWN`. Do not add a
   trap.
2. A load balancer to Cloud Run through a serverless NEG: use rule 1 of the
   `edge-backend` rules of `gcp.md`. Status `UNKNOWN`. No handshake is
   visible for this hop. Cite D15 only. Do not cite D44 or D48 (they are
   about instance groups and backend buckets).

The container cannot show the group of the client hop. A direct request
gives the container `x-forwarded-proto: https` and no TLS data (D14). Through
a load balancer, custom request headers can add the TLS version, the cipher
suite and the JA3 and JA4 fingerprints, but no variable gives the group
(D15, D20). Do not use these headers as evidence for `PQ`.

## Rules for the calls that a service or a job makes

A call from a container to an HTTPS endpoint is a `service-service` hop. Read
`egress.md` and use its rules. Always write the hop 3 rows that `egress.md`
gives for Cloud Run: one row for each different image. Cloud Run does not change the handshake of the
container (D16). The annotations `run.googleapis.com/vpc-access-connector`
and `run.googleapis.com/vpc-access-egress` (in `templateAnnotations`) show
that egress goes through a VPC. In that case, add the note "measured with direct internet egress only".

## Traps

This file has no traps of its own. It uses `TLS12-ACCEPTED` of
`openssl-tests.md`.

## Evidence

This file uses D14, D15, D16, D20 and D21 of `evidence.md`.
