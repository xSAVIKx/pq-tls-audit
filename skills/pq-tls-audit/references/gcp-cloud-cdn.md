# GCP: Cloud CDN

Load when: a backend service of `gcloud compute backend-services list` has
`enableCDN: true`, or a backend bucket of `gcloud compute backend-buckets
list` has `enableCdn: true`.

Run each command with `--project=PROJECT_ID --format=json --quiet`.

## Inventory

1. `gcloud compute backend-services list`, with the `jq` filter of command 8
   of `gcp.md`. Read `enableCDN`, `protocol` and `groups`. Do not run the
   command without the filter: the full output can contain custom request
   headers.
2. `gcloud compute backend-buckets list`. Read `enableCdn`.
3. `gcloud compute network-endpoint-groups list`. Read `networkEndpointType`
   of each NEG that is a backend.
4. `gcloud compute network-endpoint-groups list-network-endpoints NAME --global`,
   for each global internet NEG. Use `--region=REGION` for a regional one.
   It shows the FQDN or the IP address of the origin.

Cloud CDN is a setting of a backend service or a backend bucket of an
external Application Load Balancer. It has no entry point of its own. The
forwarding rule and the target proxy of `gcp.md` are the entry point.

## Rules for the `client-edge` hop

1. Use the `client-edge` rules of `gcp.md`. Do not write a second row for
   Cloud CDN.
2. Cloud CDN does not change the client handshake. The SSL policy of the
   target proxy applies to each path of the URL map, with and without Cloud
   CDN (D15, D17).
3. A cached response does not change the status. The client handshake is
   with the Google front end in each case.

## Rules for the `edge-backend` hop

The cache fill is the connection from the load balancer to the backend.
Cloud CDN does not change it. Use the first rule that matches.

1. A backend bucket: status `UNKNOWN`, as in rule 1 of `gcp.md`. Do not add a
   trap. No handshake between the load balancer and Cloud Storage is
   visible (D44).
2. Each other backend: use the `edge-backend` rules of `gcp.md` for the
   backend service. Write "Cloud CDN" after the backend name in the `Backend`
   cell.
3. For an HTTPS instance group backend, the evidence is `D1, D7, D17`. The
   cache fill offered `x25519`, `secp256r1` and `secp384r1` only (D17).
4. For an internet NEG, the evidence is `D1, D17, D18`. The cache fill
   offered no ML-KEM group, and it offered TLS 1.0 to TLS 1.3 (D17).

Do not write that Cloud CDN protects the origin hop. A high cache hit ratio
makes the cache fill less frequent. It does not change the key exchange of a
cache fill.

## Traps

This file has no traps of its own. It uses `GCP-BACKEND` and
`GCP-INTERNET-NEG` of `gcp.md`.

## Evidence

This file uses D1, D7, D15, D17, D18 and D44 of `evidence.md`.
