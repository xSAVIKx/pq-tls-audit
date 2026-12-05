# Azure: Front Door, Application Gateway, API Management, App Service, Container Apps, Load Balancer

UNVERIFIED: built from provider documentation only. No part of this file was measured.

The author has no Azure account. Each statement here comes from a Microsoft
Learn page that the author read on 2026-12-05. `evidence.md` gives the page
for each ID (D53 to D62, and D75). Do not give a status from this file more weight than
a test. A `measured` result has priority over a `docs` result.

Load when: the user names an Azure service in scope, or `az account show`
works and the user asks for Azure. This file has no measured baseline. If the
service has a public endpoint, run the tests of `openssl-tests.md` against it.

## Evidence cells in this file

1. A rule that gives `PQ`, `CLASSICAL` or `NO-TLS` has the evidence type
   `docs`. The Evidence cell names the ID, for example `D53`.
2. A rule that gives `UNKNOWN` or `N/A` follows `SKILL.md`: the evidence type
   is `-`. The Evidence cell still names the ID of the documentation, and it
   starts with the words "from docs".
3. Where the documentation says nothing about groups, the status is `UNKNOWN`
   from docs. You must then run the tests of `openssl-tests.md` on each public
   endpoint. Do not decide from the name of a service or of a policy.
4. A silence of the documentation is not a measured fact. Write it as "the
   page that was read gives no group". Do not write "no support".

## Inventory

Use `az` commands with `--output json` and with the `--query` text that is
given. The `--query` text keeps secrets and certificate data out of the
output. Use it as it is. Do not run an `az` command that creates, sets,
updates, deletes, lists keys or lists secrets.

1. `az cloud show --query name --output tsv`. The result `AzureCloud` is
   public Azure. D58 is for public Azure only.
2. `az account show --query id --output tsv`. Add `--subscription ID` to each
   later command if the user names a subscription.
3. `az extension list --query "[].{name:name,version:version}"`. The `az afd`
   commands are in the `cdn` extension, and the `az network front-door`
   commands are in the `front-door` extension (D55, D75).

   CAUTION: the Azure CLI installs a missing extension automatically the
   first time that you run one of its commands (D55). That is an install of
   software (rule 6 of `SKILL.md`). Do not run an `az afd` command if `cdn` is
   not in the list. Do not run an `az network front-door` command if
   `front-door` is not in the list. Ask the user. Without the extension,
   write the Front Door commands in "Not checked".

### Front Door (Standard and Premium)

1. `az afd profile list --query "[].{name:name,rg:resourceGroup,sku:sku.name}"`
2. `az afd endpoint list --profile-name PROFILE --resource-group RG --query "[].{name:name,hostName:hostName}"`
3. `az afd custom-domain list --profile-name PROFILE --resource-group RG --query "[].{name:name,hostName:hostName,tlsSettings:tlsSettings}"`
4. `az afd route list --profile-name PROFILE --endpoint-name ENDPOINT --resource-group RG --query "[].{name:name,forwardingProtocol:forwardingProtocol,supportedProtocols:supportedProtocols,originGroup:originGroup.id}"`
5. `az afd origin list --profile-name PROFILE --origin-group-name GROUP --resource-group RG --query "[].{name:name,hostName:hostName,httpPort:httpPort,httpsPort:httpsPort}"`

In the `tlsSettings` of command 3, read `minimumTlsVersion`,
`serverTlsGroupPolicy` and `serverTlsGroups`. These are the names in the
Azure Resource Manager reference for API version `2026-10-01` (D55). The
installed CLI can show an older set of fields. If `serverTlsGroupPolicy` is
absent, write "key exchange policy not read" and use rule 3 of the Front Door
rules. The `cdn` extension for Azure CLI 2.85.0 or later has the options
`--server-tls-group-policy` (`Custom`, `Enhanced`, `Standard`) and
`--server-tls-groups` on `az afd custom-domain create` and `update` (D55).
These two commands write. Do not run them. Name them in "What to change"
only. Do not use `az rest` with a write method.

### Front Door (classic)

1. `az network front-door list --query "[].{name:name,rg:resourceGroup,frontendEndpoints:frontendEndpoints[].hostName}"`

This command needs the `front-door` extension (D75). Read the caution above.
`az afd profile list` does not show a Front Door (classic) profile.

### Application Gateway (v2)

1. `az network application-gateway list --query "[].{name:name,rg:resourceGroup,sku:sku.name,tier:sku.tier}"`
2. `az network application-gateway ssl-policy show --gateway-name GATEWAY --resource-group RG`
3. `az network application-gateway ssl-profile list --gateway-name GATEWAY --resource-group RG --query "[].{name:name,sslPolicy:sslPolicy}"`
4. `az network application-gateway http-listener list --gateway-name GATEWAY --resource-group RG --query "[].{name:name,protocol:protocol,hostNames:hostNames,sslProfile:sslProfile.id}"`
5. `az network application-gateway http-settings list --gateway-name GATEWAY --resource-group RG --query "[].{name:name,protocol:protocol,port:port}"`
6. `az network application-gateway rule list --gateway-name GATEWAY --resource-group RG --query "[].{name:name,listener:httpListener.id,httpSettings:backendHttpSettings.id,urlPathMap:urlPathMap.id}"`

Read `policyType`, `policyName`, `minProtocolVersion` and `cipherSuites` of
command 2. Command 3 shows a listener-specific policy. A listener with an SSL
profile uses that policy, not the gateway policy (D56). Command 6 gives the
HTTP setting of each listener (D75). A rule with a `urlPathMap` can use more
than one HTTP setting. This file gives no command for the path map. For such
a rule, write one row for each HTTP setting of the gateway and add the note
"URL path map not read".

### API Management

1. `az apim list --query "[].{name:name,rg:resourceGroup,sku:sku.name,gatewayUrl:gatewayUrl}"`
2. `az apim show --name NAME --resource-group RG --query "{sku:sku.name,customProperties:customProperties}"`
3. `az apim api list --service-name NAME --resource-group RG --query "[].{name:name,serviceUrl:serviceUrl,protocols:protocols}"`

The TLS settings are in `customProperties` (D57). If the field is absent,
write "TLS settings not read".

### App Service

1. `az webapp list --query "[].{name:name,rg:resourceGroup,kind:kind,hostNames:hostNames,httpsOnly:httpsOnly}"`
2. `az webapp config show --name NAME --resource-group RG --query "{minTlsVersion:minTlsVersion,minTlsCipherSuite:minTlsCipherSuite,linuxFxVersion:linuxFxVersion,windowsFxVersion:windowsFxVersion}"`
3. `az functionapp list --query "[].{name:name,rg:resourceGroup,kind:kind,hostNames:hostNames,httpsOnly:httpsOnly}"`

Command 3 lists the function apps (D75). The page of `az webapp list` does
not say if its list includes them. If an app is in the two lists, write one
row for it.

### Container Apps

1. `az containerapp list --query "[].{name:name,rg:resourceGroup,images:properties.template.containers[].image}"`
2. `az containerapp ingress show --name NAME --resource-group RG`

### Load Balancer

1. `az network lb list --query "[].{name:name,rg:resourceGroup,sku:sku.name}"`
2. `az network lb rule list --lb-name NAME --resource-group RG --query "[].{name:name,protocol:protocol,frontendPort:frontendPort,backendPort:backendPort}"`

## Rules for Azure Front Door (Standard and Premium)

Rules 1 to 5 are for the `client-edge` hop. Rules 6 to 9 are for the
`edge-backend` hop.

1. The key exchange policy of a domain controls the groups on the client hop.
   It has three values: `Standard`, `Enhanced` and `Custom`. The default is
   `Standard`, also for existing profiles. A default Front Door domain always
   uses `Standard` (D53).
2. `Standard` has the groups `SecP256r1MLKEM768` and `X25519MLKEM768` and
   three classical groups. `Enhanced` has `SecP256r1MLKEM768` and the same
   three classical groups. It excludes the `X25519`-based groups (D53).
   Hybrid groups need TLS 1.3 and a compatible client (D53).
3. If the policy is `Standard`, `Enhanced` or absent, or if a `Custom` policy
   lists a hybrid group, the status is `PQ`, evidence type `docs`, evidence
   `D53`. Add the note "the client decides; TLS 1.2 clients get a classical
   group". An absent policy is the default `Standard` (D53), but the CLI can
   hide the field (D55).
4. If a `Custom` policy lists no hybrid group, the status is `CLASSICAL`,
   evidence type `docs`, evidence `D53`. Add the trap `AZ-AFD-KEX-POLICY`.
5. A Front Door (classic) profile or a Microsoft CDN (classic) profile has no
   key exchange policy (D53). The inventory of Front Door (classic) lists
   these profiles. The page for classic names the classical curves
   `secp384r1`, `secp256r1` and `secp521` for TLS 1.3 clients, and it names no
   hybrid group (D54). The status is
   `UNKNOWN` from docs, evidence `D53, D54`. Test it.
6. The domain key exchange policy does not configure the connection from Front
   Door to the origin. That connection is separate (D53, D54).
7. A route with `forwardingProtocol` `HttpOnly`: status `NO-TLS`, evidence type
   `config`. The `Evidence` cell is `forwardingProtocol=HttpOnly`, with the
   note "D54". You read a setting, and `config` has priority over `docs`.
   Add the trap `AZ-AFD-HTTP-ORIGIN`.
8. A route with `HttpsOnly`, or with `MatchRequest` and an HTTPS request:
   status `UNKNOWN` from docs, evidence `D54`. Front Door supports TLS 1.2
   and TLS 1.3 to the origin. The pages that were read give no group for
   that connection (D54).
9. For `UNKNOWN` in rule 8, you cannot test what Front Door offers. A test
   against the origin shows only what the origin accepts. Write that in the
   note. If the origin is a service of this account, also write its own rows
   with its own file.
10. A custom domain of Front Door Premium can have a mutual TLS setting with
    the scenario `CompleteMtlsPassthroughToOrigin` (D75). This file has no
    rule for it, and the author did not read how it changes the two hops.
    If `tlsSettings` of a domain shows this scenario, the status of the two
    hops is `UNKNOWN` from docs, evidence `D75`. Test the hostname.

## Rules for Azure Application Gateway (v2)

Rules 1 to 4 are for the `client-edge` hop. Rules 5 and 6 are for the
`edge-backend` hop.

1. The TLS policy controls the protocol versions and the cipher suites. The
   page that was read names no key exchange group (D56).
2. A gateway with the predefined policy `AppGwSslPolicy20150501`,
   `AppGwSslPolicy20170401` or `AppGwSslPolicy20170401S` cannot negotiate TLS
   1.3 (D56). The status is `CLASSICAL`, evidence type `docs`, evidence
   `D56`. A hybrid group needs TLS 1.3 (D53). Add the trap
   `AZ-APPGW-NO-TLS13`. Apply the same rule to a custom policy that is not a
   `CustomV2` policy. If you cannot tell the type of a custom policy, the
   status is `UNKNOWN` from docs, evidence `D56`.
3. TLS 1.3 is available only with the 2022 predefined policies
   (`AppGwSslPolicy20220101`, `AppGwSslPolicy20220101S`) and with `CustomV2`
   policies, and only on the v2 SKUs (D56). With one of them, the status is
   `UNKNOWN` from docs, evidence `D56`. Run the tests.
4. A gateway on an SKU `Standard` or `WAF` (v1) cannot use TLS 1.3 (D56).
   Apply rule 2.
5. The connection to the backend prefers TLS 1.3, with a fallback to TLS 1.2.
   You cannot change the TLS version or the cipher suites of this connection
   (D56). The page gives no group. The status is `UNKNOWN` from docs,
   evidence `D56`.
6. An HTTP setting with `protocol` `Http`: status `NO-TLS`, evidence type
   `config`. The `Evidence` cell is `protocol=Http`, with the note "D56".
   The gateway terminates TLS, and the traffic then
   flows unencrypted to the backend (D56). Add the trap
   `AZ-APPGW-BACKEND-HTTP`. Use the HTTP setting that the routing rule uses.

## Rules for Azure API Management

Rule 1 is for the `client-edge` hop. Rules 2 and 3 are for the `edge-backend`
hop.

1. The gateway supports TLS up to 1.3 on the client side. The page gives
   protocols and cipher suites and no group (D57). The status is `UNKNOWN`
   from docs, evidence `D57`. Run the tests. In the tiers Consumption, Basic
   v2, Standard v2 and Premium v2, the defaults of the ciphers do not change
   (D57).
2. The backend side supports TLS 1.2 by default. TLS 1.3 to the backend is
   optional (D57). The page gives no group. The status is `UNKNOWN` from
   docs, evidence `D57`.
3. An API whose `serviceUrl` starts with `http://`: status `NO-TLS`. This rule has no documentation page. The evidence
   type is `config`, and the Evidence cell is the field and its value, for
   example `serviceUrl=http://...`. Add the trap `AZ-APIM-BACKEND-HTTP`. A
   policy in the API can change the backend. You did not read policies, so
   add the note "API policies not read".

## Rules for Azure App Service

Rule 1 is for the `client-edge` hop. Rule 3 is for the hop behind the front
end.

1. If `az cloud show` gives `AzureCloud`, the status is `PQ`, evidence type
   `docs`, evidence `D58`. The front end supports `X25519MLKEM768` for
   compatible TLS 1.3 clients. This covers Web Apps and Functions on App
   Service, the default and custom domains, and the SCM endpoint (D58). Add
   the note "the client decides".
2. No customer setting enables or requires the hybrid group. The settings
   `minTlsVersion` and `minTlsCipherSuite` do not change it. A minimum of TLS
   1.3 does not require it (D58). Do not write a trap for these settings.
3. The connection between the front end and the app worker is a separate
   connection. The hybrid support does not extend to it (D58). Another page
   says that TLS ends at the network load balancers and that the app gets
   HTTP (D59). The two pages do not agree. The status is `UNKNOWN` from docs,
   evidence `D58, D59`. Add the trap `AZ-APPSVC-FRONTEND-WORKER`.
4. In a cloud other than `AzureCloud`, the status of rule 1 is `UNKNOWN`
   from docs, evidence `D58`. D58 says "public Azure".
5. A Function on Azure Container Apps is not covered by D58 (D58). Use the
   rules for Container Apps.

## Rules for Azure Container Apps

1. The HTTP ingress terminates TLS 1.2 or TLS 1.3 at the ingress point (D60).
   The page gives no group. The status of the `client-edge` hop is `UNKNOWN`
   from docs, evidence `D60`. Run the tests.
2. The page that was read gives no protocol for the connection from the ingress
   to the container. The status of the `edge-backend` hop is `UNKNOWN` from
   docs, evidence `D60`.
3. The page that was read names TLS termination for the HTTP ingress only.
   For a TCP ingress, the status is `UNKNOWN` from docs, evidence `D60`. Test
   the endpoint.

## Rules for Azure Load Balancer

1. Azure Load Balancer distributes Layer 4 TCP and UDP traffic with
   pass-through load balancing (D61). The page names no TLS handling by the
   load balancer.
2. The TLS of the service behind the load balancer ends on the backend VM.
   Test the public address with `openssl-tests.md`. Write the result in the
   `client-edge` row of the load balancer, as `aws-elb.md` and `gcp.md` do
   for a pass-through listener. The result is the result of the backend. Add
   the note "pass-through: the backend terminates TLS". If you cannot test,
   the status is `UNKNOWN` from docs, evidence `D61`. Use `proxies.md` or
   `kubernetes.md` if the VM runs a proxy.
3. The `edge-backend` hop is `N/A` from docs, evidence `D61`.
4. This pass-through reading is from the documentation only. The author
   measured the same pattern on AWS (D52), not on Azure.
5. Write no row for a rule with the protocol `Udp`. The tests use TCP.

## Egress

1. A call from a workload to an HTTPS endpoint is a `service-service` hop.
   `egress.md` gives the method. The library and its configuration in the
   workload decide the groups.
2. The Azure documentation that was read gives no library version for App
   Service, Container Apps or Functions. Read the image or the runtime and
   use `egress.md`. The runtime of an app is `linuxFxVersion` or
   `windowsFxVersion` of `az webapp config show`. The image of a container
   app is `images` of `az containerapp list`. Use the `--query` texts as
   they are: the full output of the two commands can contain environment
   variables.
3. For a Windows workload, the Schannel provider supports `x25519_mlkem768`,
   `secp256r1_mlkem768` and `secp384r1_mlkem1024` for TLS 1.3. It does not
   enable them by default. An administrator enables them with a group policy
   or a PowerShell cmdlet (D62). The page lists the groups that are enabled
   by default: `curve25519`, `nistP256` and `nistP384` (D62). The status of
   a Schannel client with the default groups is `CLASSICAL`, evidence type
   `docs`, evidence `D62`. Use this status only if the user says that the
   groups are the default. If you do not know the group configuration, or if
   an administrator enabled an ML-KEM group, the status is `UNKNOWN` from
   docs, evidence `D62`. The ML-KEM groups need a minimum Windows build (D62). An
   application that does not use Schannel has its own TLS code (`egress.md`).
4. Front Door, Application Gateway and API Management make their own calls to
   the backend. These are `edge-backend` hops, not egress. Use the rules above.
5. Azure Kubernetes Service: this file has no rule for it. For an ingress
   controller or a service mesh in a cluster, use `kubernetes.md`.

## Traps

| Trap ID | Condition | Priority |
| --- | --- | --- |
| `AZ-AFD-KEX-POLICY` | A Front Door domain has a `Custom` key exchange policy with no hybrid group. The change: select `Standard`, or add `X25519MLKEM768` or `SecP256r1MLKEM768` to the groups, and keep one classical group for TLS 1.2 clients (D53). | P1 for a public domain |
| `AZ-AFD-HTTP-ORIGIN` | A Front Door route has `forwardingProtocol` `HttpOnly`. The change: set `HttpsOnly` (D54). The hop is then TLS, with a group that the docs do not name. | P1 for a public origin, P2 for a private origin |
| `AZ-APPGW-NO-TLS13` | An Application Gateway policy cannot negotiate TLS 1.3. The change: select a 2022 predefined policy or a `CustomV2` policy on a v2 SKU (D56). The docs do not say that this makes the hop `PQ`. Record the risk. | P2 |
| `AZ-APPGW-BACKEND-HTTP` | An HTTP setting uses `Http`. The change: use `Https` (D56). | P1 for a public backend address, P2 for a private one |
| `AZ-APIM-BACKEND-HTTP` | An API has an `http://` `serviceUrl`. The change: use `https://` (D57). | P1 for a public backend address, P2 for a private one |
| `AZ-APPSVC-FRONTEND-WORKER` | The hop between the App Service front end and the worker is `UNKNOWN` and the pages disagree (D58, D59). No setting is documented. Record the risk. | P3 |
| `AZ-UNDOCUMENTED-GROUPS` | A public Azure endpoint (Application Gateway, API Management, Container Apps) is `UNKNOWN` from docs and you could not run the tests. The change: run the tests of `openssl-tests.md` from a host that has OpenSSL 3.5. | P3 |

## Evidence

This file uses D53 to D62 and D75 of `evidence.md`. It also uses D52 for a pattern
that the author measured on AWS, and it says so in rule 4 of Load Balancer.
