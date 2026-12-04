# AWS: CloudFront

Load when: `aws cloudfront list-distributions` returns a distribution.

Run each command with `--output json`. CloudFront is global.

## Inventory

1. `aws cloudfront list-distributions`
2. `aws cloudfront get-vpc-origin --id ID`, for each VPC origin of a
   distribution

## Rules

Rules 1 to 3 are for the `client-edge` hop. Rules 4 to 10 are for the
`edge-backend` hop.

1. `client-edge`: all viewer security policies support hybrid post-quantum key
   exchange by default. The result of `openssl-tests.md` decides the status. Test each alias. If the
   distribution has no alias, test its `cloudfront.net` domain name.
2. If you cannot run the tests of `openssl-tests.md`, the status is `PQ`, evidence type `docs`,
   evidence `D5`.
3. Test C decides the trap `TLS12-ACCEPTED`. If you cannot run test C, read
   `ViewerCertificate.MinimumProtocolVersion`. Add the trap if the value is not
   `TLSv1.3_2025`.
4. `edge-backend`: read each origin. Read `ViewerProtocolPolicy` of each cache
   behavior that uses the origin.
5. A custom origin with `OriginProtocolPolicy: http-only`: status `NO-TLS`,
   evidence type `config`. An S3 website endpoint is always `http-only`.
6. A custom origin with `OriginProtocolPolicy: https-only`: status
   `CLASSICAL`, evidence type `docs`, evidence `D4, D5, D9`. Do not use
   `OriginSslProtocols` as a reason. That setting does not stop TLS 1.3: in
   D9, CloudFront used TLS 1.3 with a classical group to an origin that had
   `OriginSslProtocols` set to `TLSv1.2` only.
7. A custom origin with `match-viewer`, or an S3 bucket origin
   (`S3OriginConfig`): status `CLASSICAL`, evidence type `docs`, evidence
   `D4, D5`. If a cache behavior of the origin has
   `ViewerProtocolPolicy: allow-all`, add the note "HTTP viewers can reach the
   origin without TLS".
8. A VPC origin (`VpcOriginConfig`): read `OriginProtocolPolicy` from
   `get-vpc-origin`. Then use rule 5, 6 or 7.
9. Add the trap `AWS-CF-ORIGIN` to each `CLASSICAL` row of a distribution.
10. If the origin is a load balancer, an API or a Lambda function URL of the
    same account, also write its own hops with `aws-elb.md`,
    `aws-apigateway.md` or `aws-lambda.md`.

## Traps

| Trap ID | Condition | Priority |
| --- | --- | --- |
| `AWS-CF-ORIGIN` | A CloudFront distribution connects to an origin with classical TLS. | P1 for a custom origin with a public hostname, P2 for an S3 origin or a VPC origin |

## Evidence

This file uses D4, D5 and D9 of `evidence.md`.
