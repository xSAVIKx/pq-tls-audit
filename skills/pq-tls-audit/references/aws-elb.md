# AWS: Application Load Balancer, Network Load Balancer, Classic Load Balancer

Load when: `aws elbv2 describe-load-balancers` or `aws elb
describe-load-balancers` returns a load balancer in a Region in scope.

Run each command with `--output json`. Run the Regional commands in each Region
in scope.

## Inventory

1. `aws elbv2 describe-load-balancers --region REGION`
2. `aws elbv2 describe-listeners --load-balancer-arn ARN --region REGION`
3. `aws elbv2 describe-target-groups --load-balancer-arn ARN --region REGION`
4. `aws elb describe-load-balancers --region REGION`
5. `aws elbv2 describe-target-health --target-group-arn ARN --region REGION`,
   only when rule 6 of the `edge-backend` rules needs the address of a
   target. The `Id` of a target is an IP address for the target type `ip`
   and an instance ID for the target type `instance`.
6. `aws ec2 describe-instances --instance-ids ID --region REGION --query 'Reservations[].Instances[].{id:InstanceId,privateIp:PrivateIpAddress,publicIp:PublicIpAddress}'`,
   only for an instance ID of command 5. Use the `--query` text as it is.

Do not write rows for a load balancer with `Type` `gateway`. `report.md`
names Gateway Load Balancers in "Not checked".

This skill does not cover App Runner and Global Accelerator, and the author
did not measure them. If the user names one of them, the status is `UNKNOWN`.
Ask the user for a hostname to test with `openssl-tests.md`.

## Rules for the `client-edge` hop

Do these rules for each listener. Rules 1 to 6 are the same for an `HTTPS`
listener of an Application Load Balancer and for a `TLS` listener of a
Network Load Balancer. The author measured the two types (D8, D50).

1. Read `SslPolicy` of each `HTTPS` or `TLS` listener. A policy with `-PQ-` in
   its name offers a post-quantum key exchange to TLS 1.3 clients. A policy
   with `CNSA2` in its name offers the pure group `MLKEM1024`. The other `-PQ-`
   policies offer the three hybrid groups. The `CNSA2` policies are in the
   policy list of the Application Load Balancer only. The list of the Network
   Load Balancer has no `CNSA2` policy (D3).
2. A policy without `-PQ-` in its name: status `CLASSICAL`, evidence type
   `config`.
3. If `SslPolicy` is `ELBSecurityPolicy-2016-08`, add the trap
   `AWS-DEFAULT-2016-08`. This is the default of the AWS CLI, CloudFormation
   and the CDK. The console default is
   `ELBSecurityPolicy-TLS13-1-2-Res-PQ-2025-09`. The 2016-08 policy has no
   TLS 1.3. Tests A, A2 and B do not complete against it, and the listener
   closes the connection with no alert. Test C completes. A `TLS` listener
   of a Network Load Balancer that the CLI made with no `--ssl-policy` had
   this policy and gave these results (D50).
4. A policy without `TLS13-1-3` in its name also accepts TLS versions older
   than 1.3. Add the trap `TLS12-ACCEPTED`. Confirm with test C if you can.
5. For a public listener, the result of `openssl-tests.md` decides the status.
   A `TLS` listener of a Network Load Balancer on
   `ELBSecurityPolicy-TLS13-1-2-Res-PQ-2025-09` negotiated `X25519MLKEM768`
   in tests A and B, and refused pure `MLKEM1024` (D50). The change of the
   policy needed approximately 50 seconds to apply in that one measurement.
   If the result is not the same as the configuration, test again later.
6. If you cannot run the tests of `openssl-tests.md` for a listener with a `-PQ-` policy, the status
   is `PQ`, evidence type `config`. Add the note "for clients that offer an
   ML-KEM group with TLS 1.3".
7. An `HTTP` listener is `NO-TLS`. Do not write a row if all its actions are
   `redirect` actions to HTTPS.
8. A `TCP` or `TCP_UDP` listener of a Network Load Balancer does not
   terminate TLS. The target is the TLS endpoint, and the `edge-backend` hop
   is `N/A`. The TLS session is end to end between the client and the target.
   In the measurement of a `TCP` listener, the target received the
   ClientHello of the client, and the client received the certificate of the
   target (D52). Test the TCP port of the listener with `openssl-tests.md`.
   The result is the result of the target. No setting of the load balancer
   changes it. Add the note "TCP listener: the target terminates TLS". A
   `PQ` status needs a target that supports the group. A `TCP_UDP` listener
   was not measured.
9. Write no row for a `UDP`, `QUIC` or `TCP_QUIC` listener (D78). The tests
   of `openssl-tests.md` use TLS over TCP, and this skill does not cover
   QUIC. Write the listener in "Not checked".
10. Classic Load Balancer: read `Protocol` of each listener in
   `ListenerDescriptions`. A Classic Load Balancer has no post-quantum
   support (D5). For an `HTTPS` or `SSL` listener that you cannot test, the
   status is `CLASSICAL`, evidence type `docs`, evidence `D5`. Add the trap
   `AWS-CLB` to each `HTTPS` or `SSL` listener. For an `HTTP` listener, use
   rule 7. For a `TCP` listener, use rule 8.

## Rules for the `edge-backend` hop

You cannot select the backend policy. The load balancer
selects it from the policies of its listeners. The documentation gives this
list:

| A listener uses | Backend policy | Offers PQ |
| --- | --- | --- |
| A CNSA 2.0 interop policy (Application Load Balancer only) | `ELBSecurityPolicy-TLS13-1-2-CNSA2-INTEROP3-FIPS-PQ-2026-07` | Yes, `MLKEM1024` |
| An RFC 9151 policy | `ELBSecurityPolicy-TLS13-1-2-RFC9151-INTEROP4-FIPS-2023-07` | No |
| A FIPS post-quantum policy | `ELBSecurityPolicy-TLS13-1-0-FIPS-PQ-2025-09` | Yes |
| A FIPS policy | `ELBSecurityPolicy-TLS13-1-0-FIPS-2023-04` | No |
| A post-quantum policy | `ELBSecurityPolicy-TLS13-1-0-PQ-2025-09` | Yes |
| A TLS 1.3 policy | `ELBSecurityPolicy-TLS13-1-0-2021-06` | No |
| Another policy | `ELBSecurityPolicy-2016-08` | No |

The documentation does not say which line has priority when the listeners
match more than one line. Statement D8 of `evidence.md` is a measurement of that
case on an Application Load Balancer:

- A PQ listener with a listener on `ELBSecurityPolicy-2016-08` or on a TLS 1.3
  policy: the load balancer offers the hybrid groups to the target.
- A PQ listener with a FIPS listener: the load balancer offers the hybrid
  groups to the target, with the FIPS set of classical groups.
- A PQ listener with an RFC 9151 listener: the load balancer offers classical
  groups only.

If the listener is a `TCP` or `TCP_UDP` listener, the `edge-backend` hop is
`N/A` (rule 8 of the `client-edge` rules). A `UDP`, `QUIC` or `TCP_QUIC`
listener has no rows (rule 9). Do not use the rules below for these
listeners. They are for a listener that terminates TLS.

Use the first rule that matches.

1. Read `Protocol` and `TargetType` of each target group. `HTTP`, or `TCP`
   behind a `TLS` listener: status `NO-TLS`, evidence type `config`.
2. `TargetType` is `lambda`: the load balancer calls the Lambda API. Status
   `UNKNOWN`.
3. `HTTPS` or `TLS`, and no listener has a `-PQ-` policy: status `CLASSICAL`,
   evidence type `docs`, evidence `D2, D8` for an Application Load Balancer
   or `D3, D51` for a Network Load Balancer.
4. `HTTPS` or `TLS`, a listener has an `RFC9151` policy and no listener has
   a `CNSA2` policy: status `CLASSICAL`, evidence type `docs`, evidence
   `D2, D8`, or `D3, D8` for a Network Load Balancer. If another listener has a `-PQ-` policy, add the trap
   `AWS-MIXED-LISTENERS`.
5. `HTTPS` or `TLS`, and a listener has a `CNSA2` policy: status `UNKNOWN`.
   Add the note "the documentation says that the load balancer offers
   `MLKEM1024` to the target; not measured". If another listener has an
   `RFC9151` policy, also add the note "the documentation list has the
   CNSA 2.0 line before the RFC 9151 line; this pair was not measured".
6. `HTTPS` or `TLS`, and a listener has another `-PQ-` policy: the load
   balancer offers the hybrid groups to the target, and the target decides.
   If you can reach the target address from your shell, run these tests of
   `openssl-tests.md` against it: test A, then test A again with
   `-groups SecP256r1MLKEM768:SecP384r1MLKEM1024` if the first one does not
   complete, then test B. Do not use test A2 here. It offers pure
   `MLKEM1024`, and the load balancer does not offer that group with these
   policies.
   - A hybrid group completes, and test B completes with an ML-KEM group:
     status `PQ`, evidence type `measured`. Add the note "tested from this
     shell, not from the load balancer".
   - A hybrid group completes, and test B completes with a classical group:
     status `UNKNOWN`. Add the note "the target accepts a hybrid group and
     does not prefer it; a handshake log of the target decides".
   - No hybrid group completes: status `CLASSICAL`, evidence type `measured`.
     Add the note "the target refuses the hybrid groups".
7. Rule 6 applies and you cannot reach the target: status `UNKNOWN`,
   evidence type `-`. In the `Evidence` cell, write `SslPolicy=NAME` and "the
   load balancer offers the hybrid groups (D2, D8); the hop is PQ only if the
   target accepts TLS 1.3 with one of them; a handshake log of the target
   decides". For a Network Load Balancer, write `D3, D51` in place of
   `D2, D8`. An offer of the load balancer does not prove `PQ`. In "What to
   change", add a P3 line: "confirm the negotiated group in a handshake log
   of the target".
8. The hop from a Network Load Balancer to a `TLS` target follows the policy
   of the listener, as for an Application Load Balancer. D51 is a
   measurement of a Network Load Balancer with one `TLS` listener:
   - Listener on `ELBSecurityPolicy-2016-08`: the load balancer offered
     TLS 1.2 only, with `secp256r1`, `secp384r1` and `secp521r1`.
   - Listener on `ELBSecurityPolicy-TLS13-1-2-Res-PQ-2025-09`: the load
     balancer offered the three hybrid groups with a key share for
     `X25519MLKEM768`. The target negotiated `X25519MLKEM768` over TLS 1.3.
   - The offer to the target was the same for a post-quantum client, a
     classical client and a TLS 1.2 client. The client does not change this
     hop.

   A Network Load Balancer with more than one `TLS` listener was not
   measured. For that case, use rules 3 to 7 and add the note "the mixed
   listener cases were measured on an Application Load Balancer only". The
   target in D51 supported `X25519MLKEM768`. A target without ML-KEM was
   not measured, so rule 7 stays `UNKNOWN`.
9. Classic Load Balancer: read `InstanceProtocol` of each listener in
   `ListenerDescriptions`. A `TCP` listener with `InstanceProtocol` `TCP` is
   `N/A`. For each other listener, `InstanceProtocol` `HTTP` or `TCP` is
   `NO-TLS`, evidence type `config`. `InstanceProtocol` `HTTPS` or `SSL` is
   `CLASSICAL`, evidence type `docs`, evidence `D5`, with the note "not
   measured".

The load balancer logs do not show the handshake with the target. The
connection log of an Application Load Balancer shows the group of the client
handshake in the field `tls_keyexchange`. The author read that field in a
measurement. The access log of a `TLS` listener of a Network Load Balancer
also has the field `tls_keyexchange` (D78). The author did not read that
log.

## Traps

| Trap ID | Condition | Priority |
| --- | --- | --- |
| `AWS-DEFAULT-2016-08` | A listener uses `ELBSecurityPolicy-2016-08`. | P1 for a public listener, P2 for an internal listener |
| `AWS-CLB` | A Classic Load Balancer terminates TLS. | P1 for a public one, P2 for an internal one |
| `AWS-MIXED-LISTENERS` | One listener has a `-PQ-` policy and another listener of the same load balancer has an `RFC9151` policy. The hop to the target is classical. | P2 |

## Evidence

This file uses D2, D3, D5, D8, D50, D51, D52 and D78 of `evidence.md`.
