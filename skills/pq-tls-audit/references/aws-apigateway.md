# AWS: API Gateway

Load when: one of the inventory commands returns an API or a domain name in a
Region in scope.

Run each command with `--output json` in each Region in scope.

## Inventory

1. `aws apigateway get-rest-apis --region REGION`
2. `aws apigateway get-domain-names --region REGION`
3. `aws apigatewayv2 get-apis --region REGION`
4. `aws apigatewayv2 get-domain-names --region REGION`

## Rules

Rules 1 to 4 are for the `client-edge` hop. Rule 5 is for the `edge-backend`
hop.

1. REST APIs (`apigateway get-rest-apis`): the default endpoint is
   `API_ID.execute-api.REGION.amazonaws.com`, unless
   `disableExecuteApiEndpoint` is `true`. Read `securityPolicy`. A policy with
   `_PQ_` in its name offers hybrid post-quantum key exchange. These policies
   exist for Regional and private REST APIs and domain names.
2. HTTP and WebSocket APIs (`apigatewayv2 get-apis`): the endpoint is
   `ApiEndpoint`. These APIs have the `TLS_1_2` security policy only.
3. Custom domain names: read `securityPolicy` from `apigateway
   get-domain-names`, or `DomainNameConfigurations[].SecurityPolicy` from
   `apigatewayv2 get-domain-names`. The two commands can list the same domain
   name. Write one row for each domain name.
4. The result of `openssl-tests.md` decides the status of each public endpoint. A private API is not
   reachable from the internet. If you cannot run the tests of `openssl-tests.md`: a `_PQ_` policy
   is `PQ` with evidence type `config`, and each other policy is `UNKNOWN`.
5. `edge-backend`: API Gateway supports only TLS 1.2 for outgoing connections.
   An HTTPS integration is `CLASSICAL`, evidence type `docs`, evidence `D6`.
   An AWS service integration, for example Lambda, is `UNKNOWN`. If you did
   not read the integrations, write one `UNKNOWN` row for the API.

## Traps

This file has no traps of its own.

## Evidence

This file uses D6 of `evidence.md`.
