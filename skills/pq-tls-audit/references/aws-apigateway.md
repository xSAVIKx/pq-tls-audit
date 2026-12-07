# AWS: API Gateway

Load when: one of the first four inventory commands returns an API or a
domain name in a Region in scope.

Run each command with `--output json` in each Region in scope.

## Inventory

Caution: the full output of commands 7 and 8 contains the request parameters
of each integration. They can hold secrets, for example a fixed
`Authorization` header or an API key for the backend. Use the `--query` texts
below as they are. Do not run `aws apigateway get-integration`,
`aws apigateway get-method` or `aws apigatewayv2 get-integration`.

1. `aws apigateway get-rest-apis --region REGION`
2. `aws apigateway get-domain-names --region REGION`
3. `aws apigatewayv2 get-apis --region REGION`
4. `aws apigatewayv2 get-domain-names --region REGION`
5. `aws apigateway get-base-path-mappings --domain-name NAME --region REGION`,
   for each domain name of command 2
6. `aws apigatewayv2 get-api-mappings --domain-name NAME --region REGION`, for
   each domain name of command 4
7. `aws apigateway get-resources --rest-api-id ID --embed methods --region REGION --query 'items[].{path:path,integrations:resourceMethods.*.{httpMethod:httpMethod,type:methodIntegration.type,uri:methodIntegration.uri,connectionType:methodIntegration.connectionType}}'`,
   for each REST API. Read `type`, `uri` and `connectionType` of each
   integration.
8. `aws apigatewayv2 get-integrations --api-id ID --region REGION --query 'Items[].{IntegrationType:IntegrationType,IntegrationUri:IntegrationUri,ConnectionType:ConnectionType,TlsConfig:TlsConfig}'`,
   for each HTTP API and each WebSocket API. Read `IntegrationType`,
   `IntegrationUri`, `ConnectionType` and `TlsConfig`.
9. `aws apigateway get-stages --rest-api-id ID --region REGION --query 'item[].{stage:stageName,log:accessLogSettings.format}'`,
   for each REST API. An API with no stage serves no traffic. Write the row
   of its endpoint, and add the note "no stage: the API serves no traffic".
   Use the `--query` text as it is. It leaves out the stage variables.
   `aws apigateway get-stage` reads one stage. Its output has no `item`
   list. For it, use `--query '{stage:stageName,log:accessLogSettings.format}'`.

Build the entry points:

1. Each REST API has the endpoint `API_ID.execute-api.REGION.amazonaws.com`,
   unless `disableExecuteApiEndpoint` is `true`.
2. Each HTTP API and WebSocket API has the endpoint `ApiEndpoint`, unless
   `DisableExecuteApiEndpoint` is `true`.
3. Each custom domain name is an entry point. Commands 2 and 4 can list the
   same domain name. Write one row for each domain name.
4. Write one row for each entry point. An API with a custom domain name and
   an enabled `execute-api` endpoint has two rows.

## Rules for the `client-edge` hop

1. For a public endpoint, the result of `openssl-tests.md` decides the status.
   To test a custom domain name that has no DNS record, connect to its target
   name and keep `-servername` on the custom domain name. The target name
   is `regionalDomainName` or `distributionDomainName` in `apigateway
   get-domain-names`, and `DomainNameConfigurations[].ApiGatewayDomainName`
   in `apigatewayv2 get-domain-names`.
2. REST API: read `securityPolicy` and `endpointConfiguration.types`. A policy
   with `_PQ_` in its name offers the three hybrid groups. These policies
   exist for Regional and private REST APIs and domain names only. The
   edge-optimized policy list has no `_PQ_` policy.
3. The default policy of a Regional or edge-optimized REST API is `TLS_1_0`.
   A Regional API on `TLS_1_0` refuses each ML-KEM group and accepts TLS 1.0
   to TLS 1.3 (D13). Add the traps `AWS-APIGW-NO-PQ-POLICY` and
   `TLS12-ACCEPTED`.
4. `endpointAccessMode` is `null` for the policies `TLS_1_0` and `TLS_1_2`. It
   is `BASIC` or `STRICT` for a policy that starts with `SecurityPolicy_`.
5. HTTP API and WebSocket API: these APIs have the `TLS_1_2` policy only, and
   no option changes it. An HTTP API refuses each ML-KEM group (D13). Status
   `CLASSICAL`. Add the trap `AWS-APIGW-HTTP-API`. If you cannot run the
   tests, the evidence type is `docs`, evidence `D13, D19`. For a WebSocket
   API, add the note "measured on an HTTP API only".
6. Custom domain name: read `securityPolicy` from `apigateway
   get-domain-names`, or `DomainNameConfigurations[].SecurityPolicy` from
   `apigatewayv2 get-domain-names`. The policy of the domain name decides the
   handshake on that domain name. The policy of the mapped API does not.
7. A domain name with a `_PQ_` policy does not change the `execute-api`
   endpoint of the mapped API. If that endpoint is enabled and the API has no
   `_PQ_` policy, the `execute-api` row is `CLASSICAL`. Add the trap
   `AWS-APIGW-DEFAULT-ENDPOINT` to that row.
8. A domain name with a `_PQ_` policy accepts mappings to REST APIs only. An
   HTTP API cannot be `PQ` at API Gateway.
9. If you cannot run the tests for a REST API or a domain name, for example
   for a private API: a `_PQ_` policy is `PQ`, evidence type `config`, with
   the note "for clients that offer a hybrid ML-KEM group with TLS 1.3". A
   Regional or private endpoint with another policy is `CLASSICAL`, evidence
   type `config`. An edge-optimized endpoint is `UNKNOWN`.
10. These policies accept TLS 1.3 only: a policy with `TLS13_1_3` in its
    name, and the edge-optimized policy `SecurityPolicy_TLS13_2025_EDGE`
    (D6). Each other policy also accepts TLS 1.2. For each other policy, add
    the trap `TLS12-ACCEPTED`. Confirm with test C if you can.

## Rules for the `edge-backend` hop

Write one row for each API and each different integration target. Use the
first rule that matches.

1. The integration is an AWS service integration, for example Lambda (`type`
   `AWS` or `AWS_PROXY`): API Gateway calls an AWS API in the AWS network.
   Status `UNKNOWN`. Do not add a trap.
2. The integration is `MOCK`: status `N/A`.
3. The integration `uri` starts with `http://` or `ws://`: status `NO-TLS`,
   evidence type `config`.
4. REST API with an `https://` integration: status `CLASSICAL`, evidence type
   `docs`, evidence `D6, D10`. The API offers TLS 1.2 as the highest version
   and no `x25519`. Add the trap `AWS-APIGW-EGRESS`.
5. HTTP API with an `https://` integration: status `CLASSICAL`, evidence type
   `docs`, evidence `D10`. The API offers TLS 1.3 with `x25519` and no ML-KEM
   group. Add the trap `AWS-APIGW-EGRESS`.
6. A VPC link integration (`connectionType` `VPC_LINK`) of a REST API has an
   `http://` or `https://` URI. Use rule 3 or 4, and add the note "measured
   for an internet integration only".
7. A VPC link integration of an HTTP API has no URL. `IntegrationUri` is the
   ARN of a load balancer listener or of a Cloud Map service (D22). If
   `TlsConfig` is present, the integration uses HTTPS: status `CLASSICAL`,
   evidence type `docs`, evidence `D10, D22`, the trap `AWS-APIGW-EGRESS`
   and the note "measured for an internet integration only". If `TlsConfig`
   is absent: status `UNKNOWN`. Add the note "a VPC link with no `TlsConfig`;
   the integration uses HTTPS only with a TLS configuration (D22)".
8. WebSocket API with an `https://` or `wss://` integration: status
   `UNKNOWN`. Add the note "not measured for a WebSocket API; a REST API
   offered TLS 1.2 and an HTTP API offered TLS 1.3, each with no ML-KEM
   group (D10)".
9. If you did not read the integrations, write one `UNKNOWN` row for the API.

The security policy of the API or of the domain name does not change the
outgoing connection. A REST API with a `_PQ_` policy offers the same TLS 1.2
to its integration (D10). This is different from an Application Load
Balancer, where the listener policy changes the offer to the target.

The backend and the access log cannot show the group of the client hop. The
integration request has no header with the client TLS data. The access log
has `$context.tlsVersion` and `$context.cipherSuite` only (D19).

## Traps

| Trap ID | Condition | Priority |
| --- | --- | --- |
| `AWS-APIGW-NO-PQ-POLICY` | A REST API endpoint or a custom domain name has no `_PQ_` policy and its `client-edge` status is `CLASSICAL`. The change: select a `_PQ_` policy. For an edge-optimized endpoint, first change the endpoint type to Regional. | P1 for a public endpoint, P2 for a private one |
| `AWS-APIGW-DEFAULT-ENDPOINT` | A custom domain name has a `_PQ_` policy, and the `execute-api` endpoint of the mapped API is enabled and classical. The change: set `disableExecuteApiEndpoint` to `true`, or select a `_PQ_` policy for the API. | P1 |
| `AWS-APIGW-HTTP-API` | An HTTP API or a WebSocket API has a public endpoint. You cannot select a security policy for it (D19). The change is an architecture change: put a CloudFront distribution in front of it, or use a REST API with a `_PQ_` policy. With CloudFront, the hop from CloudFront to the API stays classical (`aws-cloudfront.md`). | P1 |
| `AWS-APIGW-EGRESS` | An API calls an HTTPS integration with classical TLS. No setting of API Gateway changes this hop, and a `_PQ_` policy on the API is not sufficient. Record the risk. The architecture options: put the backend behind an Application Load Balancer with a `-PQ-` policy and send the clients to that load balancer, not through API Gateway (`aws-elb.md`, D8), or use a private integration (VPC link) to keep the classical hop off the public internet. | P2 |

## Evidence

This file uses D6, D8, D10, D13, D19 and D22 of `evidence.md`.
