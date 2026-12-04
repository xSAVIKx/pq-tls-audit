# Workload egress: the calls that a workload makes

Load when: a Cloud Run service or job exists, a Lambda function exists, or
the user names a workload that calls an HTTPS endpoint.

A call from a workload to an HTTPS endpoint is a `service-service` hop. The
workload is the TLS client. The TLS library and the TLS configuration of the
workload decide which groups it offers. The platform does not change the
handshake: Cloud Run with direct internet egress sent the ClientHello of the
container to the server (D16).

You cannot see these calls from the cloud API. You can read which image or
runtime a workload uses. That tells you what the workload can offer. It does
not tell you which endpoints it calls.

## Inventory

1. Cloud Run: use the inventory of `gcp-cloud-run.md`. Read the image of each
   container in `spec.template.spec.containers[].image`.
2. Lambda: use the inventory of `aws-lambda.md`. Read `runtime`, `arch`,
   `package` and `opensslConf`.
3. For each other workload, use the data that the user gives: the image, the
   language and the TLS library.

Read the TLS library of a container image only with the permission of the
user (rule 6 of `SKILL.md`). These commands start a local container with no
network. They change nothing in the cloud account. Replace `IMAGE`.

1. `docker run --rm --network none --entrypoint openssl IMAGE version`
2. For a Python image, if command 1 finds no `openssl` program:
   `docker run --rm --network none --entrypoint python3 IMAGE -c "import ssl; print(ssl.OPENSSL_VERSION)"`
3. `docker run --rm --network none --entrypoint cat IMAGE /etc/ssl/openssl.cnf`
4. `docker run --rm --network none --entrypoint cat IMAGE /etc/crypto-policies/back-ends/opensslcnf.config`

Command 4 fails with "No such file or directory" on an image with no
system-wide crypto policy. That is a valid result. Amazon Linux 2023 has this
file, and the OpenSSL configuration at `/etc/pki/tls/openssl.cnf` includes it.
Debian images do not have it.

In the two configuration files, look for a `Groups` line. A `Groups` line
with no ML-KEM group stops the post-quantum offer, also with OpenSSL 3.5.

If you do not have permission, or the image has no shell tools, do not guess
the library from the image name. Ask the user, or use rule 7 below.

## Rules for the `client-edge` hop and the `edge-backend` hop

This file has no rules for these hops. Use the provider file of the entry
point.

## Rules for the `service-service` hop

`From` is the workload. `To` is the endpoint that the user names, or
"outbound HTTPS" if no endpoint is known. Use the first rule that matches.

1. You have a handshake record of the call that shows the group, for example
   a server log of the destination or a test that the user ran in the
   workload: use it. Evidence type `measured`.
2. The workload is a Lambda function: use the Lambda lines of
   `aws-lambda.md`.
3. The application does not use the OpenSSL of the image. Go, Java and Rust
   with `rustls` have their own TLS code, and Node.js usually has its own
   copy of OpenSSL. Status `UNKNOWN`. Add the note "the TLS code of the language
   runtime decides; not measured".
4. The configuration has a `Groups` line with no ML-KEM group: status
   `CLASSICAL`, evidence type `config`. Write the `Groups` line as evidence.
5. The OpenSSL version is older than 3.5.0: status `CLASSICAL`, evidence type
   `config`. Write the version line as evidence. Add the note "OpenSSL before
   3.5 has no ML-KEM group without an added provider (D16)".
6. The OpenSSL version is 3.5.0 or later, with no `Groups` line: the workload
   offers `X25519MLKEM768` by default (D16). If the destination is known and
   test A of `openssl-tests.md` completes against it, the status is `PQ`,
   evidence type `config`, with the note "the client offers the group and the
   destination accepts it; no handshake of the workload was read". If the
   destination is not known or you cannot test it, the status is `UNKNOWN`,
   with the note "the client offers `X25519MLKEM768`; the destination
   decides".
7. You do not know the TLS library: status `UNKNOWN`. Do not write one row
   for each workload. Write one line in "Not checked": "Workload egress: the
   TLS library of each image decides. Not checked for N workloads."

An application can set its own groups in code. Rules 4 to 6 describe the
default of the library. A `measured` result has priority.

## Traps

This file has no traps of its own. `aws-lambda.md` defines
`AWS-LAMBDA-CRYPTO-POLICY`.

Priority of a row with no trap: P1 for a `CLASSICAL` hop to an endpoint on
the public internet, P2 for a `CLASSICAL` hop in the provider network. The
change for rule 5 is a base image with OpenSSL 3.5 or later. The change for
rule 4 is to add `X25519MLKEM768` to the `Groups` line.

## Evidence

This file uses D16 of `evidence.md`. The Lambda lines use D12.
