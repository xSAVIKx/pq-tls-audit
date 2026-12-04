# Evidence statements

Use these statements as `docs` evidence. Each line has the date of its last
check. If you can read the source page, confirm the statement. If the page now
says something different, use the page and write the difference in the report.

A line of the type `measurement` is a test result of the author, not a
provider statement.

| ID | Type | Last checked | Statement | Source |
| --- | --- | --- | --- | --- |
| D1 | provider documentation | 2026-12-04 | GCP: post-quantum key exchange applies to frontend TLS connections only. It is on by default since October 2026. `DEFERRED` turns it off until October 2027. | https://docs.cloud.google.com/load-balancing/docs/ssl-policies-concepts |
| D2 | provider documentation | 2026-12-04 | AWS ELB: the default policy, the `CNSA2` policies and the backend policy list of `aws-elb.md`. | https://docs.aws.amazon.com/elasticloadbalancing/latest/application/describe-ssl-policies.html |
| D3 | provider documentation | 2026-12-04 | AWS ELB: the same for the Network Load Balancer. | https://docs.aws.amazon.com/elasticloadbalancing/latest/network/describe-ssl-policies.html |
| D4 | provider documentation | 2026-12-04 | CloudFront to origin: the groups are `prime256v1`, `secp384r1` and `X25519`. | https://docs.aws.amazon.com/AmazonCloudFront/latest/DeveloperGuide/secure-connections-supported-ciphers-cloudfront-to-origin.html |
| D5 | provider documentation | 2026-12-04 | AWS: service status list. CloudFront origins "coming soon". Classic Load Balancer "No PQC plan". | https://aws.amazon.com/security/post-quantum-cryptography/aws-pq-readiness-confidentiality/ |
| D6 | provider documentation | 2026-12-04 | API Gateway: PQ policy names, and TLS 1.2 only for outgoing connections. | https://docs.aws.amazon.com/apigateway/latest/developerguide/apigateway-security-policies-list.html |
| D7 | measurement | 2026-12-03 | GCP, a measurement by the author on 2026-12-03, not a provider statement: a global external Application Load Balancer offered `x25519`, `secp256r1` and `secp384r1` to an HTTPS instance group backend, and negotiated `X25519` over TLS 1.3. The backend supported `X25519MLKEM768`. | https://serhiichuk.dev/blog/post-quantum-tls-audit-gcp-aws/ |
| D8 | measurement | 2026-12-04 | AWS, a measurement by the author on 2026-12-04, not a provider statement: one Application Load Balancer with an HTTPS target group. With a listener on `ELBSecurityPolicy-2016-08` only, it offered TLS 1.2 with `secp256r1`, `secp384r1` and `secp521r1` to the target. With a listener on `ELBSecurityPolicy-TLS13-1-2-Res-PQ-2025-09`, it offered the three hybrid groups and negotiated `X25519MLKEM768` over TLS 1.3. A second listener on `ELBSecurityPolicy-2016-08`, on a TLS 1.3 policy or on a FIPS policy did not remove the hybrid groups. A second listener on an RFC 9151 policy removed them. | https://serhiichuk.dev/blog/post-quantum-tls-audit-gcp-aws/ |
| D9 | measurement | 2026-12-04 | AWS, a measurement by the author on 2026-12-04, not a provider statement: CloudFront offered `secp256r1`, `x25519` and `secp384r1` to a custom origin and negotiated `secp256r1` over TLS 1.3. The origin supported `X25519MLKEM768`. The result was the same for a post-quantum viewer and a classical viewer. | https://serhiichuk.dev/blog/post-quantum-tls-audit-gcp-aws/ |

## How to add a statement

1. Use the next free ID. Do not use an ID again for a different statement.
2. Write one statement in one line. Give the source URL and the date of the
   check.
3. Refer to the ID from the provider file that uses it.
