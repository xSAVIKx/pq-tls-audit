#!/usr/bin/env bash
# Measures the three gaps that skills/pq-tls-audit/references/kubernetes.md left open after scripts/lab/kubernetes.sh:
#   envoy-gateway : the hop from the gateway to an HTTPS backend with no BackendTLSPolicy, and the hop with a
#                   BackendTLSPolicy and an EnvoyProxy backendTLS.ecdhCurves list (ML-KEM only, ML-KEM first), against
#                   a PQ origin and against classical origins.
#   linkerd       : the hop from a meshed pod to an unmeshed pod (plain TCP and application TLS), and from an
#                   unmeshed client to a meshed server.
#   ingress       : ingress-nginx and Traefik with default settings against an origin that has no ML-KEM
#                   (OpenSSL with "-groups x25519", and TLS 1.2 only).
# Third lab (more targets, added after the first run of the three above):
#   eg-more       : Envoy Gateway with TLS 1.2 origins that have an RSA certificate or an ECDSA P-256 certificate and
#                   ecdhCurves lists with and without P-256; a TLS 1.3 origin that accepts P-256 only (Hello Retry
#                   Request); the Backend resource with spec.tls; a route to a backend that accepts plain HTTP.
#   ingress-hrr   : ingress-nginx and Traefik with default settings against a TLS 1.3 origin that accepts P-256 only.
# Each case runs once. The origins are "openssl s_server -www -trace" in pods. The negotiated group comes from the trace
# of the origin (ServerHello key_share, or the ServerKeyExchange curve in TLS 1.2), not from the client.
# Usage: kubernetes-gaps.sh [--keep] [--reuse] [--out DIR] [--rmi] [--kind PATH] [TARGET ...]
#   TARGET  one of: envoy-gateway linkerd ingress eg-more ingress-hrr. With no TARGET, the first three run.
#   --out   result directory (default: ./kubernetes-gaps-out). Use a path that the docker daemon can see.
#   --kind  path of the kind binary (default: kind on PATH). Use a pinned release and check its sha256.
#   --keep  do not delete the kind cluster at the end
#   --reuse use the kind cluster that exists (a development aid; it skips the cluster setup). Give the --out directory
#           of the run that made the cluster: it has the certificate. A target that ran before can fail the second time.
#   --rmi   also remove the kindest/node images that this run pulled. It removes no other image.
# Needs the same tools as kubernetes.sh: docker, kind, kubectl, helm, curl, python3, and an OpenSSL 3.5 or later on
# the host (PQ_OPENSSL). The chart versions are the ones of kubernetes.sh. The script uses its own kubeconfig.
# On a shared host, run it through the job limiter of that host, if it has one.
# Exit code: 0 when each target ran, 1 when a needed program is missing or the cluster did not start, 2 for a wrong argument. Read summary.txt.
set -uo pipefail

SSL=${PQ_OPENSSL:-openssl}
KIND=kind
CLUSTER=pqk8sgaps
OUT=./kubernetes-gaps-out
KEEP=0
REUSE=0
RMI=0
TARGETS=""
V_INGRESS_NGINX=4.15.1
V_ENVOY_GATEWAY=1.10.0
V_TRAEFIK=43.1.0
V_LINKERD=2026.12.1
WEB_IMAGE=nginx:alpine
ORIGIN_IMAGE=haproxy:lts
CAP_IMAGE=nicolaka/netshoot:latest
SNI=pqlab
while [ $# -gt 0 ]; do
  case "$1" in
    --keep) KEEP=1 ;;
    --reuse) REUSE=1; KEEP=1 ;;
    --rmi) RMI=1 ;;
    --out) [ $# -ge 2 ] || { echo "--out needs a directory" >&2; exit 2; }; shift; OUT=$1 ;;
    --kind) [ $# -ge 2 ] || { echo "--kind needs a path" >&2; exit 2; }; shift; KIND=$1 ;;
    -h | --help) sed -n '2,28p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    -*) echo "unknown option: $1" >&2; exit 2 ;;
    *) TARGETS="$TARGETS $1" ;;
  esac
  shift
done
[ -n "$TARGETS" ] || TARGETS="envoy-gateway linkerd ingress"
for t in $TARGETS; do
  case "$t" in
    envoy-gateway | linkerd | ingress | eg-more | ingress-hrr) ;;
    *) echo "unknown target: $t (one of: envoy-gateway linkerd ingress eg-more ingress-hrr)" >&2; exit 2 ;;
  esac
done
# Check the programs before the script deletes or creates a cluster. The cleanup is not active yet.
for b in docker "$KIND" kubectl helm curl python3 "$SSL"; do
  command -v "$b" >/dev/null 2>&1 || { echo "$b is not installed or not on the PATH. The script changed nothing." >&2; exit 1; }
done
mkdir -p "$OUT"
OUT=$(cd "$OUT" && pwd)
W=$OUT/work
mkdir -p "$W"
export KUBECONFIG=$OUT/kubeconfig
PFPIDS=""
NODE_IMAGES_BEFORE=$(docker image ls -q kindest/node | sort -u)

log() { printf '%s\n' "$*" | tee -a "$OUT/summary.txt"; }

cleanup() {
  # wait: the port-forward ends before the script deletes the cluster. A PID that pf_stop ended is not a child, and wait returns at once.
  for p in $PFPIDS; do kill "$p" 2>/dev/null; wait "$p" 2>/dev/null; done
  if [ "$KEEP" -eq 0 ]; then "$KIND" delete cluster --name "$CLUSTER" >/dev/null 2>&1; fi
  if [ "$RMI" -eq 1 ] && [ "$KEEP" -eq 0 ]; then
    for i in $(docker image ls -q kindest/node | sort -u); do
      printf '%s\n' "$NODE_IMAGES_BEFORE" | grep -qx "$i" || docker rmi "$i" >/dev/null 2>&1
    done
  fi
}
trap cleanup EXIT

# ---- helpers ----
# trace_summary LOG: the groups of each hello message of an openssl -trace log, and the curve of a TLS 1.2 key exchange.
trace_summary() {
  awk '
    /ClientHello, Length/ { n++; sec[n]="CH"; next }
    /ServerHello, Length/ { n++; sec[n]="SH"; next }
    /HelloRetryRequest/ { hrr=1 }
    /gmt_unix_time=0xCF21AD74/ { hrr=1; hr[n]=1 }
    /ServerKeyExchange, Length/ { n++; sec[n]="SKE"; next }
    /extension_type=supported_groups/ { s="sg"; next }
    /extension_type=key_share/ { s="ks"; next }
    /extension_type=supported_versions/ { s="sv"; next }
    /extension_type=/ { s=""; next }
    s=="sg" && /\([0-9]+\)$/ { sg[n]=sg[n] (sg[n]?",":"") $1; next }
    s=="ks" && /NamedGroup:/ { ks[n]=ks[n] (ks[n]?",":"") $2; next }
    sec[n]=="SKE" && /NamedGroup|named_curve|curve/ { ks[n]=ks[n] (ks[n]?",":"") $0; next }
    END { for (i=1;i<=n;i++) { if (sec[i]=="CH") printf "ClientHello supported_groups=[%s] key_share=[%s]\n", sg[i], ks[i]; else if (sec[i]=="SH") printf "ServerHello%s key_share=[%s]\n", (hr[i] ? " (HelloRetryRequest)" : ""), ks[i]; else printf "ServerKeyExchange curve=[%s]\n", ks[i] } if (hrr) print "HelloRetryRequest seen" }
  ' "$1"
}
pf_start() { # NAMESPACE TARGET LOCAL:REMOTE ...: start a port-forward in the background. Sets PF_PID.
  kubectl -n "$1" port-forward "$2" "${@:3}" > "$OUT/pf-$$.log" 2>&1 &
  PF_PID=$!
  PFPIDS="$PFPIDS $PF_PID"
  sleep 3
}
pf_stop() { kill "$1" 2>/dev/null; wait "$1" 2>/dev/null; }
# probe LABEL PORT HOST DEPLOY: one request through the data plane, then the trace of the origin Deployment DEPLOY.
probe() {
  local d=$OUT/$1 t code
  mkdir -p "$d"
  t=$(date -u +%Y-%m-%dT%H:%M:%SZ)
  code=$(curl -sk -m 20 --resolve "$3:$2:127.0.0.1" -o "$d/body.txt" -w '%{http_code}' "https://$3:$2/" 2>&1)
  sleep 2
  kubectl -n lab logs "deploy/$4" --since-time="$t" > "$d/origin-trace.txt" 2>&1
  log "$1: HTTP status through the data plane: $code (origin $4)"
  trace_summary "$d/origin-trace.txt" | sed "s/^/$1: origin trace: /" | tee -a "$OUT/summary.txt"
  grep -e '^Shared groups' -e 'Protocol  :' -e '^New, ' "$d/body.txt" | tr -s ' ' | sed "s/^/$1: origin status page: /" | tee -a "$OUT/summary.txt"
  grep -i -m3 -e 'error' -e 'alert' -e 'no shared' -e 'wrong version' "$d/origin-trace.txt" | cut -c1-120 | sed "s/^/$1: origin log: /" | tee -a "$OUT/summary.txt"
}
helm_install() { # NAME CHART NAMESPACE args...
  local n=$1 c=$2 ns=$3; shift 3
  helm upgrade --install "$n" "$c" -n "$ns" --create-namespace --wait --timeout 400s "$@" > "$OUT/helm-$n.log" 2>&1 || log "helm $n: failed: $(tail -3 "$OUT/helm-$n.log" | tr '\n' ' ')"
}
images_of() { # NAMESPACE
  kubectl get pods -n "$1" -o json | python3 -I -c '
import json,sys
for p in json.load(sys.stdin)["items"]:
    for c in p["status"].get("initContainerStatuses", []) + p["status"].get("containerStatuses", []):
        print(c["name"], c["image"], c["imageID"].split("@")[-1])
' | sort -u | sed "s/^/image($1): /" | tee -a "$OUT/summary.txt"
}

# ---- cluster and origins ----
# origin NAME NAMESPACE "s_server args" [SECRET]: a TLS origin with the OpenSSL of ORIGIN_IMAGE, and a Service with the same name.
origin() {
  local name=$1 ns=$2 args=$3 secret=${4:-pqlab-tls} a list=""
  for a in $args; do list="$list, \"$a\""; done
  kubectl apply -f - >/dev/null <<EOF
apiVersion: apps/v1
kind: Deployment
metadata: {name: $name, namespace: $ns}
spec:
  replicas: 1
  selector: {matchLabels: {app: $name}}
  template:
    metadata: {labels: {app: $name}}
    spec:
      containers:
      - name: origin
        image: $ORIGIN_IMAGE
        command: [stdbuf, -oL, openssl, s_server, -accept, "4433", -cert, /c/tls.crt, -key, /c/tls.key, -www, -trace${list}]
        securityContext: {runAsUser: 0}
        ports: [{containerPort: 4433}]
        volumeMounts: [{name: c, mountPath: /c}]
      volumes: [{name: c, secret: {secretName: $secret}}]
---
apiVersion: v1
kind: Service
metadata: {name: $name, namespace: $ns}
spec:
  selector: {app: $name}
  ports: [{name: https, port: 4433, targetPort: 4433, appProtocol: https}]
EOF
}
cluster_up() {
  "$KIND" version | tee -a "$OUT/summary.txt"
  "$KIND" delete cluster --name "$CLUSTER" >/dev/null 2>&1
  "$KIND" create cluster --name "$CLUSTER" --wait 120s > "$OUT/kind-create.log" 2>&1 || { log "kind create cluster failed: $(tail -5 "$OUT/kind-create.log" | tr '\n' ' ')"; exit 1; }
  kubectl get nodes -o wide | tee -a "$OUT/summary.txt"
  "$SSL" version | tee "$OUT/host-openssl.txt"
  "$SSL" req -x509 -newkey ec -pkeyopt ec_paramgen_curve:prime256v1 -nodes -keyout "$W/key.pem" -out "$W/cert.pem" \
    -days 2 -subj /CN=pqlab -addext subjectAltName=DNS:pqlab,DNS:pq.test,DNS:origin.lab.svc >/dev/null 2>&1 \
    || { log "could not create the certificate with $SSL (OpenSSL 3.5 or later is needed; set PQ_OPENSSL)"; exit 1; }
  kubectl create ns lab >/dev/null
  kubectl -n lab create secret tls pqlab-tls --cert="$W/cert.pem" --key="$W/key.pem" >/dev/null
  # origin     : PQ (X25519MLKEM768 and X25519)
  # origin-cl  : OpenSSL with "-groups x25519" (TLS 1.3 and 1.2 allowed, no ML-KEM)
  # origin-t12 : TLS 1.2 only, group x25519
  origin origin lab "-groups X25519MLKEM768:X25519"
  origin origin-cl lab "-groups x25519"
  origin origin-t12 lab "-tls1_2 -groups x25519"
  local o
  for o in origin origin-cl origin-t12; do kubectl -n lab rollout status "deploy/$o" --timeout=300s >/dev/null || log "$o did not start"; done
  images_of lab
}
cap_up() {
  kubectl apply -f - >/dev/null <<EOF
apiVersion: v1
kind: Pod
metadata: {name: cap, namespace: default}
spec:
  hostNetwork: true
  containers:
  - name: cap
    image: $CAP_IMAGE
    command: [sleep, infinity]
    securityContext: {capabilities: {add: [NET_ADMIN, NET_RAW]}}
EOF
  kubectl wait --for=condition=Ready pod/cap --timeout=300s >/dev/null || log "capture pod did not start"
  kubectl exec cap -- tshark --version | head -1 | tee -a "$OUT/summary.txt"
}
cap_start() { kubectl exec cap -- sh -c 'rm -f /tmp/c.pcap; nohup tshark -q -i any -f tcp -w /tmp/c.pcap >/tmp/tshark.log 2>&1 &' >/dev/null 2>&1; sleep 3; }
# cap_stop LABEL: print the TLS hellos and the plain HTTP requests between pods (the 10.244 network of kind).
cap_stop() {
  local d=$OUT/$1; mkdir -p "$d"
  sleep 2
  kubectl exec cap -- sh -c 'pkill tshark; sleep 1' >/dev/null 2>&1
  kubectl exec cap -- tshark -r /tmp/c.pcap -d tcp.port==80,tls -d tcp.port==4433,tls -d tcp.port==4143,tls \
    -Y 'tls.handshake.type==1 || tls.handshake.type==2' -T fields -E separator=' | ' \
    -e ip.src -e ip.dst -e tcp.dstport -e tls.handshake.type -e tls.handshake.extensions_key_share_group -e tls.handshake.extensions_server_name 2>/dev/null > "$d/hello.txt"
  kubectl exec cap -- tshark -r /tmp/c.pcap -Y 'http.request' -T fields -E separator=' | ' \
    -e ip.src -e ip.dst -e tcp.dstport -e http.request.method -e http.request.uri 2>/dev/null > "$d/http.txt"
  # hello fields: src | dst | dstport | type (1 ClientHello, 2 ServerHello) | key_share groups (decimal; 4588 is X25519MLKEM768, 29 is x25519) | SNI
  grep '^10\.244' "$d/hello.txt" | grep -v -e '| 6443 ' -e '| 10250 ' | sed "s/^/$1 wire hello: /" | tee -a "$OUT/summary.txt"
  grep '^10\.244' "$d/http.txt" | grep -v '^10\.244\.0\.1 ' | sed "s/^/$1 wire plain HTTP: /" | tee -a "$OUT/summary.txt"
}

# ====================================================================
# Envoy Gateway
# ====================================================================
eg_base() { # SERVICE [PORT]: Gateway and HTTPRoute to SERVICE (port 4433 by default)
  kubectl apply -f - >/dev/null <<EOF
apiVersion: gateway.networking.k8s.io/v1
kind: Gateway
metadata: {name: gw, namespace: lab}
spec:
  gatewayClassName: eg
  listeners:
  - name: https
    protocol: HTTPS
    port: 443
    hostname: pqlab
    tls:
      mode: Terminate
      certificateRefs: [{name: pqlab-tls}]
    allowedRoutes: {namespaces: {from: Same}}
---
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata: {name: lab, namespace: lab}
spec:
  parentRefs: [{name: gw}]
  hostnames: [pqlab]
  rules:
  - backendRefs: [{name: $1, port: ${2:-4433}}]
EOF
}
eg_btp() { # SERVICE
  kubectl -n lab delete backendtlspolicy --all --ignore-not-found >/dev/null 2>&1
  kubectl apply -f - >/dev/null <<EOF
apiVersion: gateway.networking.k8s.io/v1
kind: BackendTLSPolicy
metadata: {name: btp-$1, namespace: lab}
spec:
  targetRefs: [{group: "", kind: Service, name: $1}]
  validation:
    hostname: pqlab
    caCertificateRefs: [{group: "", kind: ConfigMap, name: pqlab-ca}]
EOF
}
eg_case() { # LABEL SERVICE: one request through the gateway, with a fresh port-forward to the proxy pod
  local pod
  sleep 12
  kubectl -n envoy-gateway-system rollout status deploy -l app.kubernetes.io/component=proxy --timeout=200s >/dev/null 2>&1
  pod=$(kubectl -n envoy-gateway-system get pod -l app.kubernetes.io/component=proxy --field-selector=status.phase=Running -o name | head -n 1)
  pf_start envoy-gateway-system "$pod" 19443:10443 19000:19000
  curl -s localhost:19000/config_dump | python3 -I -c '
import json,sys
d=json.load(sys.stdin)
for c in d["configs"]:
    for ac in c.get("dynamic_active_clusters", []):
        cl=ac["cluster"]
        if not cl["name"].startswith("httproute/lab/"): continue
        ts=cl.get("transport_socket", {})
        curves=[]
        def walk(o):
            if isinstance(o,dict):
                for k,v in o.items():
                    if k=="ecdh_curves": curves.append(v)
                    walk(v)
            elif isinstance(o,list):
                for v in o: walk(v)
        walk(cl)
        print("upstream cluster", cl["name"], "transport_socket", ts.get("name","none"), "ecdh_curves", curves or "not set")
' | sed "s/^/$1: envoy config_dump: /" | tee -a "$OUT/summary.txt"
  probe "$1" 19443 "$SNI" "$2"
  pf_stop "$PF_PID"
}
# eg_class_free: remove the finalizers of the GatewayClass "eg". When the controller is gone, a deleted class stays
# in the state Terminating. The next install then ignores the parametersRef of the class (no ecdhCurves list).
eg_class_free() {
  kubectl get gatewayclass eg >/dev/null 2>&1 || return 0
  kubectl delete gatewayclass eg --wait=false >/dev/null 2>&1
  kubectl patch gatewayclass eg --type=merge -p '{"metadata":{"finalizers":null}}' >/dev/null 2>&1
  kubectl wait --for=delete gatewayclass/eg --timeout=60s >/dev/null 2>&1
}
do_envoy_gateway() {
  log "== envoy-gateway chart $V_ENVOY_GATEWAY"
  helm_install eg oci://docker.io/envoyproxy/gateway-helm envoy-gateway-system --version "$V_ENVOY_GATEWAY"
  kubectl -n lab create configmap pqlab-ca --from-file=ca.crt="$W/cert.pem" >/dev/null
  kubectl apply -f - >/dev/null <<EOF
apiVersion: gateway.networking.k8s.io/v1
kind: GatewayClass
metadata: {name: eg}
spec: {controllerName: gateway.envoyproxy.io/gatewayclass-controller}
EOF
  eg_base origin
  for _ in $(seq 1 40); do kubectl -n envoy-gateway-system get pod -l app.kubernetes.io/component=proxy -o name 2>/dev/null | grep -q . && break; sleep 3; done
  kubectl -n envoy-gateway-system wait --for=condition=Ready pod -l app.kubernetes.io/component=proxy --timeout=200s >/dev/null
  images_of envoy-gateway-system
  log "== envoy-gateway: no BackendTLSPolicy, origin speaks TLS only (Service has appProtocol https)"
  eg_case eg-nopolicy-pq origin
  log "== envoy-gateway: BackendTLSPolicy, default settings"
  local svc
  for svc in origin origin-cl origin-t12; do
    eg_base "$svc"; eg_btp "$svc"
    eg_case "eg-default-$svc" "$svc"
  done
  kubectl apply -f - >/dev/null <<EOF
apiVersion: gateway.networking.k8s.io/v1
kind: GatewayClass
metadata: {name: eg}
spec:
  controllerName: gateway.envoyproxy.io/gatewayclass-controller
  parametersRef: {group: gateway.envoyproxy.io, kind: EnvoyProxy, name: ep, namespace: envoy-gateway-system}
EOF
  local v g y c
  for v in pqonly pqfirst; do
    [ "$v" = pqonly ] && g=X25519MLKEM768
    [ "$v" = pqfirst ] && g=X25519MLKEM768:X25519
    y=""; for c in ${g//:/ }; do y="$y
    - $c"; done
    log "== envoy-gateway: EnvoyProxy backendTLS.ecdhCurves = $g"
    kubectl apply -f - >/dev/null <<EOF
apiVersion: gateway.envoyproxy.io/v1alpha1
kind: EnvoyProxy
metadata: {name: ep, namespace: envoy-gateway-system}
spec:
  backendTLS:
    ecdhCurves:$y
EOF
    for svc in origin origin-cl origin-t12; do
      eg_base "$svc"; eg_btp "$svc"
      eg_case "eg-$v-$svc" "$svc"
    done
  done
  kubectl -n lab delete gateway gw httproute lab backendtlspolicy --all --ignore-not-found --timeout=120s >/dev/null 2>&1
  kubectl delete gatewayclass eg --timeout=60s >/dev/null 2>&1
  kubectl -n envoy-gateway-system delete envoyproxy ep --ignore-not-found >/dev/null 2>&1
  helm uninstall eg -n envoy-gateway-system >/dev/null
  eg_class_free
}

# ====================================================================
# Linkerd
# ====================================================================
# lk_metrics LABEL POD_IP: the tls label values that the proxy admin port reports.
lk_metrics() {
  kubectl exec cap -- curl -s -m 10 "http://$2:4191/metrics" > "$OUT/$1-metrics.txt" 2>&1
  grep -e '^tcp_open_total' -e 'authz_allow_total' -e 'request_statuses_total' "$OUT/$1-metrics.txt" \
    | sed -n 's/^\([a-z_]*\){.*\(peer="[a-z]*"\).*\(tls="[a-z_]*"\)\(,no_tls_reason="[a-z_]*"\)\{0,1\}.*$/\1 \2 \3\4/p' \
    | sort | uniq -c | sort -rn | head -n 8 | sed "s/^/$1 proxy metrics: /" | tee -a "$OUT/summary.txt"
}
do_linkerd() {
  helm repo add linkerd-edge https://helm.linkerd.io/edge >/dev/null 2>&1; helm repo update >/dev/null 2>&1
  log "== linkerd edge chart $V_LINKERD"
  local k=$W/linkerd; mkdir -p "$k"
  "$SSL" req -x509 -newkey ec -pkeyopt ec_paramgen_curve:prime256v1 -nodes -keyout "$k/ca.key" -out "$k/ca.crt" -days 3 \
    -subj /CN=root.linkerd.cluster.local -addext basicConstraints=critical,CA:TRUE -addext keyUsage=critical,keyCertSign,cRLSign >/dev/null 2>&1
  "$SSL" req -newkey ec -pkeyopt ec_paramgen_curve:prime256v1 -nodes -keyout "$k/issuer.key" -out "$k/issuer.csr" -subj /CN=identity.linkerd.cluster.local >/dev/null 2>&1
  printf 'basicConstraints=critical,CA:TRUE,pathlen:0\nkeyUsage=critical,keyCertSign,cRLSign\n' > "$k/ext.cnf"
  "$SSL" x509 -req -in "$k/issuer.csr" -CA "$k/ca.crt" -CAkey "$k/ca.key" -CAcreateserial -out "$k/issuer.crt" -days 2 -extfile "$k/ext.cnf" >/dev/null 2>&1
  helm_install linkerd-crds linkerd-edge/linkerd-crds linkerd --version "$V_LINKERD"
  helm_install linkerd-control-plane linkerd-edge/linkerd-control-plane linkerd --version "$V_LINKERD" \
    --set-file identityTrustAnchorsPEM="$k/ca.crt" --set-file identity.issuer.tls.crtPEM="$k/issuer.crt" --set-file identity.issuer.tls.keyPEM="$k/issuer.key"
  # Namespace lk is meshed. Namespace un is not meshed. Each has a plain web server, a TLS origin (trace on) and a client.
  local ns
  kubectl create ns lk >/dev/null; kubectl annotate ns lk linkerd.io/inject=enabled >/dev/null
  kubectl create ns un >/dev/null
  for ns in lk un; do
    kubectl -n $ns create secret tls pqlab-tls --cert="$W/cert.pem" --key="$W/key.pem" >/dev/null
    kubectl apply -f - >/dev/null <<EOF
apiVersion: apps/v1
kind: Deployment
metadata: {name: web, namespace: $ns}
spec:
  replicas: 1
  selector: {matchLabels: {app: web}}
  template:
    metadata: {labels: {app: web}}
    spec:
      containers: [{name: web, image: "nginx:alpine", ports: [{containerPort: 80}]}]
---
apiVersion: v1
kind: Service
metadata: {name: web, namespace: $ns}
spec:
  selector: {app: web}
  ports: [{name: http, port: 80, targetPort: 80}]
---
apiVersion: apps/v1
kind: Deployment
metadata: {name: cli, namespace: $ns}
spec:
  replicas: 1
  selector: {matchLabels: {app: cli}}
  template:
    metadata: {labels: {app: cli}}
    spec:
      containers: [{name: cli, image: "curlimages/curl:latest", command: [sleep, infinity]}]
EOF
    origin origin $ns "-groups X25519MLKEM768:X25519"
    kubectl -n $ns rollout status deploy/web --timeout=300s >/dev/null
    kubectl -n $ns rollout status deploy/cli --timeout=300s >/dev/null
    kubectl -n $ns rollout status deploy/origin --timeout=300s >/dev/null
  done
  # The pods of the first rollout can start before the injector serves. Restart them, then print the container names.
  kubectl -n linkerd rollout status deploy/linkerd-proxy-injector --timeout=200s >/dev/null
  kubectl -n lk rollout restart deploy/web deploy/cli deploy/origin >/dev/null
  for ns in lk un; do
    kubectl -n $ns rollout status deploy/web --timeout=300s >/dev/null
    kubectl -n $ns rollout status deploy/cli --timeout=300s >/dev/null
    kubectl -n $ns rollout status deploy/origin --timeout=300s >/dev/null
  done
  sleep 5
  images_of lk; images_of un
  kubectl get pod -n lk -o custom-columns=NS:.metadata.namespace,NAME:.metadata.labels.app,CONTAINERS:.spec.containers[*].name --no-headers | sed 's/^/pods (meshed namespace lk): /' | tee -a "$OUT/summary.txt"
  kubectl get pod -n un -o custom-columns=NS:.metadata.namespace,NAME:.metadata.labels.app,CONTAINERS:.spec.containers[*].name --no-headers | sed 's/^/pods (unmeshed namespace un): /' | tee -a "$OUT/summary.txt"
  cap_up
  local wl wu ol ou t
  wl=$(kubectl -n lk get pod -l app=web -o jsonpath='{.items[0].status.podIP}')
  wu=$(kubectl -n un get pod -l app=web -o jsonpath='{.items[0].status.podIP}')
  ol=$(kubectl -n lk get pod -l app=origin -o jsonpath='{.items[0].status.podIP}')
  ou=$(kubectl -n un get pod -l app=origin -o jsonpath='{.items[0].status.podIP}')
  : "$wl $wu $ol $ou"
  lk_case() { # LABEL FROM_NS ORIGIN_NS URL: one request, wire capture, origin trace
    t=$(date -u +%Y-%m-%dT%H:%M:%SZ)
    cap_start
    kubectl exec -n "$2" deploy/cli -c cli -- curl -sk -m 15 -o "/tmp/body" -w "$1 http=%{http_code} remote=%{remote_ip}\n" "$4" | tee -a "$OUT/summary.txt"
    cap_stop "$1"
    if [ -n "$3" ]; then
      kubectl -n "$3" logs deploy/origin --since-time="$t" > "$OUT/$1-origin-trace.txt" 2>&1
      trace_summary "$OUT/$1-origin-trace.txt" | sed "s/^/$1 origin trace: /" | tee -a "$OUT/summary.txt"
    fi
  }
  log "== linkerd baseline: meshed client to meshed pod, plain HTTP"
  lk_case lk-to-meshed-plain lk "" "http://web.lk/"
  log "== linkerd: meshed client to unmeshed pod, plain HTTP"
  lk_case lk-to-unmeshed-plain lk "" "http://web.un/"
  lk_metrics lk-to-unmeshed-plain "$(kubectl -n lk get pod -l app=cli -o jsonpath='{.items[0].status.podIP}')"
  log "== linkerd: meshed client to unmeshed pod, application TLS (client TLS 1.3 from curl)"
  lk_case lk-to-unmeshed-tls lk un "https://origin.un:4433/"
  lk_metrics lk-to-unmeshed-tls "$(kubectl -n lk get pod -l app=cli -o jsonpath='{.items[0].status.podIP}')"
  log "== linkerd control: unmeshed client to unmeshed pod, application TLS"
  lk_case un-to-unmeshed-tls un un "https://origin.un:4433/"
  log "== linkerd: unmeshed client to meshed server, plain HTTP"
  lk_case un-to-meshed-plain un "" "http://web.lk/"
  lk_metrics un-to-meshed-plain "$wl"
  log "== linkerd: unmeshed client to meshed server, application TLS"
  lk_case un-to-meshed-tls un lk "https://origin.lk:4433/"
  lk_metrics un-to-meshed-tls "$ol"
  log "== linkerd: meshed client to meshed server, application TLS (TLS inside the mesh TLS)"
  lk_case lk-to-meshed-tls lk lk "https://origin.lk:4433/"
}

# ====================================================================
# ingress-nginx and Traefik, classical origins, default settings
# ====================================================================
ingress_yaml() { # CLASS NAME EXTRA_ANNOTATIONS: Ingress with the hosts pqlab (origin-cl) and pqlab12 (origin-t12)
  cat <<EOF
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: $2
  namespace: lab
  annotations:
$3
spec:
  ingressClassName: $1
  tls: [{hosts: [pqlab, pqlab12, pqlabpq], secretName: pqlab-tls}]
  rules:
  - host: pqlab
    http:
      paths: [{path: /, pathType: Prefix, backend: {service: {name: origin-cl, port: {number: 4433}}}}]
  - host: pqlab12
    http:
      paths: [{path: /, pathType: Prefix, backend: {service: {name: origin-t12, port: {number: 4433}}}}]
  - host: pqlabpq
    http:
      paths: [{path: /, pathType: Prefix, backend: {service: {name: origin, port: {number: 4433}}}}]
EOF
}
ingress_cases() { # LABEL PORT
  probe "$1-origin-x25519only" "$2" pqlab origin-cl
  probe "$1-origin-tls12only" "$2" pqlab12 origin-t12
  probe "$1-origin-pq-control" "$2" pqlabpq origin
}
do_ingress() {
  helm repo add ingress-nginx https://kubernetes.github.io/ingress-nginx >/dev/null 2>&1
  helm repo add traefik https://traefik.github.io/charts >/dev/null 2>&1; helm repo update >/dev/null 2>&1
  log "== ingress-nginx chart $V_INGRESS_NGINX, default settings"
  helm_install ingress-nginx ingress-nginx/ingress-nginx ingress-nginx --version "$V_INGRESS_NGINX" \
    --set controller.service.type=ClusterIP --set controller.admissionWebhooks.enabled=false
  images_of ingress-nginx
  ingress_yaml nginx lab '    nginx.ingress.kubernetes.io/backend-protocol: "HTTPS"' | kubectl apply -f - >/dev/null
  pf_start ingress-nginx deploy/ingress-nginx-controller 19443:443
  sleep 8
  ingress_cases ingress-nginx 19443
  pf_stop "$PF_PID"
  kubectl delete ingress lab -n lab >/dev/null
  helm uninstall ingress-nginx -n ingress-nginx >/dev/null

  log "== traefik chart $V_TRAEFIK, default settings"
  helm_install traefik traefik/traefik traefik --version "$V_TRAEFIK"
  images_of traefik
  kubectl apply -f - >/dev/null <<EOF
apiVersion: traefik.io/v1alpha1
kind: ServersTransport
metadata: {name: insecure, namespace: lab}
spec: {insecureSkipVerify: true}
EOF
  local s
  for s in origin origin-cl origin-t12; do
    kubectl -n lab annotate svc "$s" traefik.ingress.kubernetes.io/service.serverstransport=lab-insecure@kubernetescrd --overwrite >/dev/null
  done
  ingress_yaml traefik lab-tr '    traefik.ingress.kubernetes.io/router.entrypoints: websecure
    traefik.ingress.kubernetes.io/router.tls: "true"' | kubectl apply -f - >/dev/null
  pf_start traefik "$(kubectl -n traefik get pod -o name | head -n 1)" 19443:8443
  sleep 8
  ingress_cases traefik 19443
  pf_stop "$PF_PID"
  kubectl delete ingress lab-tr -n lab >/dev/null
  helm uninstall traefik -n traefik >/dev/null
}

# ====================================================================
# Third lab: more origins, Envoy Gateway extras, HRR in the ingress controllers
# ====================================================================
# extra_origins_up: origins of the third lab. A TLS 1.3 origin with P-256 only, TLS 1.2 origins with an RSA certificate
# and with an ECDSA P-256 certificate that accepts P-256, and a plain HTTP web server.
extra_origins_up() {
  "$SSL" req -x509 -newkey rsa:2048 -nodes -keyout "$W/rsa-key.pem" -out "$W/rsa-cert.pem" \
    -days 2 -subj /CN=pqlab -addext subjectAltName=DNS:pqlab,DNS:pq.test,DNS:origin.lab.svc >/dev/null 2>&1
  kubectl -n lab create secret tls pqlab-rsa-tls --cert="$W/rsa-cert.pem" --key="$W/rsa-key.pem" >/dev/null 2>&1
  # origin-p256   : TLS 1.3 and 1.2 allowed, group P-256 only (ECDSA certificate)
  # origin-t12p   : TLS 1.2 only, groups x25519 and P-256, ECDSA P-256 certificate
  # origin-t12r   : TLS 1.2 only, group x25519, RSA 2048 certificate
  # origin-t12rp  : TLS 1.2 only, groups x25519 and P-256, RSA 2048 certificate
  origin origin-p256 lab "-groups P-256"
  origin origin-t12p lab "-tls1_2 -groups x25519:P-256"
  origin origin-t12r lab "-tls1_2 -groups x25519" pqlab-rsa-tls
  origin origin-t12rp lab "-tls1_2 -groups x25519:P-256" pqlab-rsa-tls
  kubectl apply -f - >/dev/null <<EOF2
apiVersion: apps/v1
kind: Deployment
metadata: {name: web, namespace: lab}
spec:
  replicas: 1
  selector: {matchLabels: {app: web}}
  template:
    metadata: {labels: {app: web}}
    spec:
      containers: [{name: web, image: "$WEB_IMAGE", ports: [{containerPort: 80}]}]
---
apiVersion: v1
kind: Service
metadata: {name: web, namespace: lab}
spec:
  selector: {app: web}
  ports: [{name: http, port: 80, targetPort: 80}]
EOF2
  local o
  for o in origin-p256 origin-t12p origin-t12r origin-t12rp web; do kubectl -n lab rollout status "deploy/$o" --timeout=300s >/dev/null || log "$o did not start"; done
  images_of lab
}
# eg_curves LIST: set the EnvoyProxy backendTLS.ecdhCurves list (names separated by a colon). "none" removes the list.
eg_curves() {
  local y="" c
  if [ "$1" = none ]; then
    kubectl -n envoy-gateway-system delete envoyproxy ep --ignore-not-found >/dev/null 2>&1
    kubectl apply -f - >/dev/null <<EOF2
apiVersion: gateway.networking.k8s.io/v1
kind: GatewayClass
metadata: {name: eg}
spec: {controllerName: gateway.envoyproxy.io/gatewayclass-controller}
EOF2
    return
  fi
  for c in ${1//:/ }; do y="$y
    - $c"; done
  kubectl apply -f - >/dev/null <<EOF2
apiVersion: gateway.envoyproxy.io/v1alpha1
kind: EnvoyProxy
metadata: {name: ep, namespace: envoy-gateway-system}
spec:
  backendTLS:
    ecdhCurves:$y
---
apiVersion: gateway.networking.k8s.io/v1
kind: GatewayClass
metadata: {name: eg}
spec:
  controllerName: gateway.envoyproxy.io/gatewayclass-controller
  parametersRef: {group: gateway.envoyproxy.io, kind: EnvoyProxy, name: ep, namespace: envoy-gateway-system}
EOF2
}
eg_backend() { # NAME SERVICE: a Backend resource with spec.tls, and a route to it
  kubectl -n lab delete backendtlspolicy --all --ignore-not-found >/dev/null 2>&1
  kubectl apply -f - >/dev/null <<EOF2
apiVersion: gateway.envoyproxy.io/v1alpha1
kind: Backend
metadata: {name: $1, namespace: lab}
spec:
  endpoints:
  - fqdn: {hostname: $2.lab.svc.cluster.local, port: 4433}
  tls:
    caCertificateRefs: [{group: "", kind: ConfigMap, name: pqlab-ca}]
    sni: pqlab
---
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata: {name: lab, namespace: lab}
spec:
  parentRefs: [{name: gw}]
  hostnames: [pqlab]
  rules:
  - backendRefs: [{group: gateway.envoyproxy.io, kind: Backend, name: $1}]
EOF2
}
do_eg_more() {
  log "== eg-more: envoy-gateway chart $V_ENVOY_GATEWAY with the Backend API on"
  eg_class_free
  helm_install eg oci://docker.io/envoyproxy/gateway-helm envoy-gateway-system --version "$V_ENVOY_GATEWAY" \
    --set config.envoyGateway.extensionApis.enableBackend=true
  kubectl -n lab create configmap pqlab-ca --from-file=ca.crt="$W/cert.pem" >/dev/null 2>&1
  kubectl create configmap pqlab-ca-rsa -n lab --from-file=ca.crt="$W/rsa-cert.pem" >/dev/null 2>&1
  eg_curves none
  eg_base origin
  for _ in $(seq 1 40); do kubectl -n envoy-gateway-system get pod -l app.kubernetes.io/component=proxy -o name 2>/dev/null | grep -q . && break; sleep 3; done
  kubectl -n envoy-gateway-system wait --for=condition=Ready pod -l app.kubernetes.io/component=proxy --timeout=200s >/dev/null
  images_of envoy-gateway-system
  kubectl explain backend.spec.tls --api-version=gateway.envoyproxy.io/v1alpha1 2>&1 | head -40 > "$OUT/backend-tls-explain.txt"
  local svc l
  # Item 4: no BackendTLSPolicy, backend that accepts plain HTTP on port 80.
  log "== eg-more: no BackendTLSPolicy, backend accepts plain HTTP only (port 80)"
  eg_base web 80
  eg_case eg-nopolicy-plainweb web
  # Item 1: TLS 1.2 origins and ecdhCurves lists. The certificate of the origin: E = ECDSA P-256, R = RSA 2048.
  for svc in origin-t12p origin-t12r origin-t12rp; do
    eg_base "$svc"; eg_btp "$svc"
    case "$svc" in origin-t12r*) kubectl -n lab patch backendtlspolicy "btp-$svc" --type=json -p '[{"op":"replace","path":"/spec/validation/caCertificateRefs/0/name","value":"pqlab-ca-rsa"}]' >/dev/null ;; esac
    eg_curves none
    eg_case "eg-curve-none-$svc" "$svc"
  done
  for l in X25519MLKEM768 X25519MLKEM768:X25519 X25519MLKEM768:P-256 X25519MLKEM768:X25519:P-256; do
    log "== eg-more: EnvoyProxy backendTLS.ecdhCurves = $l"
    eg_curves "$l"
    for svc in origin-t12p origin-t12r origin-t12rp; do
      eg_base "$svc"; eg_btp "$svc"
      case "$svc" in origin-t12r*) kubectl -n lab patch backendtlspolicy "btp-$svc" --type=json -p '[{"op":"replace","path":"/spec/validation/caCertificateRefs/0/name","value":"pqlab-ca-rsa"}]' >/dev/null ;; esac
      eg_case "eg-curve-${l//:/_}-$svc" "$svc"
    done
  done
  eg_curves none
  # Item 2: HRR in Envoy Gateway, BackendTLSPolicy default, origin that accepts P-256 only.
  log "== eg-more: BackendTLSPolicy default, TLS 1.3 origin with P-256 only"
  eg_base origin-p256; eg_btp origin-p256
  eg_case eg-default-origin-p256 origin-p256
  # Item 3: Backend resource with spec.tls, default settings.
  log "== eg-more: Backend resource with spec.tls, default settings"
  for svc in origin origin-cl origin-p256; do
    eg_backend "be-$svc" "$svc"
    eg_case "eg-backend-$svc" "$svc"
  done
  kubectl -n lab delete gateway gw httproute lab backendtlspolicy backend --all --ignore-not-found --timeout=120s >/dev/null 2>&1
  kubectl delete gatewayclass eg --timeout=60s >/dev/null 2>&1
  kubectl -n envoy-gateway-system delete envoyproxy ep --ignore-not-found >/dev/null 2>&1
  helm uninstall eg -n envoy-gateway-system >/dev/null
  eg_class_free
}
ingress_p256_yaml() { # CLASS NAME EXTRA_ANNOTATIONS: Ingress with the host pqlab to origin-p256
  cat <<EOF2
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: $2
  namespace: lab
  annotations:
$3
spec:
  ingressClassName: $1
  tls: [{hosts: [pqlab], secretName: pqlab-tls}]
  rules:
  - host: pqlab
    http:
      paths: [{path: /, pathType: Prefix, backend: {service: {name: origin-p256, port: {number: 4433}}}}]
EOF2
}
do_ingress_hrr() {
  helm repo add ingress-nginx https://kubernetes.github.io/ingress-nginx >/dev/null 2>&1
  helm repo add traefik https://traefik.github.io/charts >/dev/null 2>&1; helm repo update >/dev/null 2>&1
  log "== ingress-hrr: ingress-nginx chart $V_INGRESS_NGINX, default settings, origin with P-256 only"
  helm_install ingress-nginx ingress-nginx/ingress-nginx ingress-nginx --version "$V_INGRESS_NGINX" \
    --set controller.service.type=ClusterIP --set controller.admissionWebhooks.enabled=false
  ingress_p256_yaml nginx lab '    nginx.ingress.kubernetes.io/backend-protocol: "HTTPS"' | kubectl apply -f - >/dev/null
  pf_start ingress-nginx deploy/ingress-nginx-controller 19443:443
  sleep 8
  probe ingress-nginx-origin-p256 19443 pqlab origin-p256
  pf_stop "$PF_PID"
  kubectl delete ingress lab -n lab >/dev/null
  helm uninstall ingress-nginx -n ingress-nginx >/dev/null
  log "== ingress-hrr: traefik chart $V_TRAEFIK, default settings, origin with P-256 only"
  helm_install traefik traefik/traefik traefik --version "$V_TRAEFIK"
  kubectl apply -f - >/dev/null <<EOF2
apiVersion: traefik.io/v1alpha1
kind: ServersTransport
metadata: {name: insecure, namespace: lab}
spec: {insecureSkipVerify: true}
EOF2
  kubectl -n lab annotate svc origin-p256 traefik.ingress.kubernetes.io/service.serverstransport=lab-insecure@kubernetescrd --overwrite >/dev/null
  ingress_p256_yaml traefik lab-tr '    traefik.ingress.kubernetes.io/router.entrypoints: websecure
    traefik.ingress.kubernetes.io/router.tls: "true"' | kubectl apply -f - >/dev/null
  pf_start traefik "$(kubectl -n traefik get pod -o name | head -n 1)" 19443:8443
  sleep 8
  probe traefik-origin-p256 19443 pqlab origin-p256
  pf_stop "$PF_PID"
  kubectl delete ingress lab-tr -n lab >/dev/null
  helm uninstall traefik -n traefik >/dev/null
}

# ---- run ----
if [ "$REUSE" -eq 1 ] && "$KIND" get clusters 2>/dev/null | grep -qx "$CLUSTER"; then
  "$KIND" export kubeconfig --name "$CLUSTER" >/dev/null 2>&1
  if [ ! -f "$W/cert.pem" ] || [ ! -f "$W/key.pem" ]; then
    log "--reuse: $W has no cert.pem and key.pem. Give the --out directory of the run that made the cluster."
    exit 1
  fi
else
  cluster_up
fi
for t in $TARGETS; do
  case "$t" in
    eg-more | ingress-hrr) extra_origins_up; break ;;
  esac
done
for t in $TARGETS; do
  case "$t" in
    envoy-gateway) do_envoy_gateway ;;
    linkerd) do_linkerd ;;
    ingress) do_ingress ;;
    eg-more) do_eg_more ;;
    ingress-hrr) do_ingress_hrr ;;
  esac
done
log "done"
