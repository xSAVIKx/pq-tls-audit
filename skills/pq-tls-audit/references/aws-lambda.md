# AWS: Lambda function URLs and Lambda functions

Load when: `aws lambda list-functions` returns a function in a Region in
scope.

Run each command with `--output json` in each Region in scope.

## Inventory

Caution: the full output of `aws lambda list-functions` contains the
environment variables of each function. They can hold secrets. Use the
`--query` text below as it is. Do not run
`aws lambda get-function-configuration` or `aws lambda get-function`.

1. `aws lambda list-functions --region REGION --query 'Functions[].{name:FunctionName,runtime:Runtime,arch:Architectures,package:PackageType,opensslConf:Environment.Variables.OPENSSL_CONF}'`
2. `aws lambda list-function-url-configs --function-name NAME --region REGION`,
   for each function

If the Region has more than 50 functions, ask the user which functions are in
scope. In a run with no questions, do command 2 for the functions that the
scope names, and write the other functions in "Not checked".

Each `FunctionUrl` of command 2 is an entry point. Its hostname is
`URL_ID.lambda-url.REGION.on.aws`.

## Rules for the `client-edge` hop

1. A function URL is an endpoint of AWS for the account of the user. It is
   not a third party. Do not add the trap `EDGE-NOT-YOURS`.
2. A function URL has no TLS setting. `AuthType` does not change the TLS
   handshake.
3. The result of `openssl-tests.md` decides the status. A function URL
   negotiated `X25519MLKEM768` with no setting (D11).
4. If you cannot run the tests, the status is `PQ`, evidence type `docs`,
   evidence `D11`. Add the note "a measurement in one Region; AWS has no
   documentation statement for function URLs".
5. If test C completes, add the trap `TLS12-ACCEPTED`. In "What to change",
   write "no setting of a function URL changes the TLS versions".

## Rules for the `edge-backend` hop

1. The hop from the function URL to the function is a call in the AWS
   network. Status `UNKNOWN`. Do not add a trap.
2. The function cannot show the group of the client hop. It receives the
   headers `x-amzn-tls-version` and `x-amzn-tls-cipher-suite`, and no header
   with the group (D11). Do not use these headers as evidence for `PQ`.

## Rules for the calls that a function makes

A call from a function to an HTTPS endpoint is a `service-service` hop. Read
`egress.md` and use its rules. These lines apply to Lambda:

1. Runtime `python3.13` and `opensslConf` is `null`: the OpenSSL
   configuration of the runtime has a `Groups` line with no ML-KEM group.
   Status `CLASSICAL`, evidence type `docs`, evidence `D12`. Add the trap
   `AWS-LAMBDA-CRYPTO-POLICY`. If `arch` is `x86_64`, add the note "measured
   on `arm64` only".
2. `opensslConf` is not `null`: the function replaces the OpenSSL
   configuration. Status `UNKNOWN`, evidence type `-`. In the `Evidence`
   cell, write `OPENSSL_CONF=VALUE` and "a handshake record of the function
   decides; in D12, an empty configuration file gave `X25519MLKEM768`". A
   configuration fact does not prove `PQ`.
3. Each other runtime, and each function with `package` `Image`: status
   `UNKNOWN`, evidence type `-`. In the `Evidence` cell, write the runtime
   and "measured for `python3.13` only". A function with `package` `Image`
   has no runtime value. Write "package `Image`" for it.
4. Write one row for each group of functions with the same runtime and the
   same rule, not one row for each function. Write the number of functions in
   the `From` cell.

## Traps

| Trap ID | Condition | Priority |
| --- | --- | --- |
| `AWS-LAMBDA-CRYPTO-POLICY` | A function on the `python3.13` runtime uses the default OpenSSL configuration. Its outgoing TLS offers no ML-KEM group. The change: give the function an OpenSSL configuration file with `X25519MLKEM768` in the `Groups` line, and point `OPENSSL_CONF` to it. An empty file also removes the other limits of the configuration. | P1 for a call to an endpoint on the public internet, or if the destination is not known. P2 for a call in the AWS network. These are the priorities of `egress.md`. |

## Evidence

This file uses D11 and D12 of `evidence.md`.
