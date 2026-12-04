# GCP: Cloud Run

Load when: `gcloud run services list` returns a service.

Run each command with `--project=PROJECT_ID --format=json --quiet`. If the
Cloud Run API is not enabled, the project has no services.

## Inventory

1. `gcloud run services list`. It lists the services of all regions.
2. `gcloud run services describe SERVICE --region=REGION`, if you need a
   field that the list does not show
3. `gcloud run jobs list`. Jobs have no URL. Use them for `egress.md` only.

Read these fields of each service:

- The annotation `run.googleapis.com/urls`: a JSON list of the `run.app`
  URLs. A service usually has two: `NAME-PROJECT_NUMBER.REGION.run.app` and
  `NAME-HASH.a.run.app`. `status.url` is one of them.
- The annotation `run.googleapis.com/ingress`: `all`, `internal` or
  `internal-and-cloud-load-balancing`.
- The annotation `run.googleapis.com/default-url-disabled`: `true` means that
  the service has no `run.app` entry point.
- `spec.template.spec.containers[].image`: the image, for `egress.md`. For a
  job, the path is `spec.template.spec.template.spec.containers[].image`.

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
   and write the row. The TLS handshake completes and is post-quantum, and
   the HTTP response is 404 (D14, D21). Add the note "ingress `VALUE`: this
   URL serves no application traffic from the internet". Do not write a line
   in "What to change" for this row.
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
   visible for this hop (D15).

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
and `run.googleapis.com/vpc-access-egress` show that egress goes through a
VPC. In that case, add the note "measured with direct internet egress only".

## Traps

This file has no traps of its own. It uses `TLS12-ACCEPTED` of
`openssl-tests.md`.

## Evidence

This file uses D14, D15, D16, D20 and D21 of `evidence.md`.
