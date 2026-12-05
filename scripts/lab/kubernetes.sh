#!/usr/bin/env bash
# Rebuilds the Kubernetes lab of skills/pq-tls-audit/references/kubernetes.md.
# It starts one kind cluster and installs one data plane at a time with helm. The origin is an
# "openssl s_server -www -trace -groups X25519MLKEM768:X25519" in a pod (image ORIGIN_IMAGE, OpenSSL 3.5).
# It measures these roles:
#   server    : the data plane is the TLS server. The host probes it with openssl s_client (tests A, A2, B, C
#               of openssl-tests.md) through "kubectl port-forward", which forwards plain TCP.
#   upstream  : the data plane is a TLS client of the origin. The trace of the origin pod shows the ClientHello.
#   mesh      : proxy to proxy mTLS (Istio sidecar, Istio ambient ztunnel, Linkerd). A capture pod with
#               hostNetwork runs tshark on the node and prints the ClientHello and the ServerHello.
# Variants: "default" (no group setting), and the setting that enables PQ (see each target). The ingress
# targets also run "classical" (X25519 only), to show that the setting works.
# Usage: kubernetes.sh [--keep] [--out DIR] [--rmi] [--kind PATH] [TARGET ...]
#   TARGET  one of: ingress-nginx envoy-gateway istio traefik linkerd. With no TARGET, all targets run.
#   --out   result directory (default: ./kubernetes-out). Use a path that the docker daemon can see.
#   --kind  path of the kind binary (default: kind on PATH). Use a pinned release and check its sha256.
#   --keep  do not delete the kind cluster at the end
#   --rmi   also remove the kind node images (kindest/node) that this run pulled. It removes no other image.
# The script uses its own kubeconfig in the result directory. It does not touch ~/.kube/config.
# Needs: docker (a rootless daemon works when cgroup v2 is delegated), kind, kubectl, helm, curl, python3,
# and an OpenSSL 3.5 or later on the host (set PQ_OPENSSL to its path).
# Network: the cluster pulls images and charts from the internet. The script uses no cloud account.
# Chart versions are pinned below. The images are the defaults of the chart versions.
# The script starts a cluster in containers. On a shared host, run it through the job limiter of that host,
# if it has one.
# Exit code: 0 when each target ran, 1 when a needed program is missing or the cluster did not start,
# 2 for a wrong argument. A failed step inside a target does not change the exit code. Read summary.txt.
# The script uses the GNU program timeout. On macOS, install coreutils and put gtimeout on the PATH as timeout.
set -uo pipefail

SSL=${PQ_OPENSSL:-openssl}
KIND=kind
CLUSTER=pqk8s
OUT=./kubernetes-out
KEEP=0
RMI=0
TARGETS=""
V_INGRESS_NGINX=4.15.1
V_ENVOY_GATEWAY=1.10.0
V_ISTIO=1.30.9
V_TRAEFIK=43.1.0
V_LINKERD=2026.12.1
ORIGIN_IMAGE=haproxy:lts
CAP_IMAGE=nicolaka/netshoot:latest
SNI=pqlab
MESH_SNI=pq.test
while [ $# -gt 0 ]; do
  case "$1" in
    --keep) KEEP=1 ;;
    --rmi) RMI=1 ;;
    --out) [ $# -ge 2 ] || { echo "--out needs a directory" >&2; exit 2; }; shift; OUT=$1 ;;
    --kind) [ $# -ge 2 ] || { echo "--kind needs a path" >&2; exit 2; }; shift; KIND=$1 ;;
    -h | --help) sed -n '2,28p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    -*) echo "unknown option: $1" >&2; exit 2 ;;
    *) TARGETS="$TARGETS $1" ;;
  esac
  shift
done
[ -n "$TARGETS" ] || TARGETS="ingress-nginx envoy-gateway istio traefik linkerd"
# Check the names before the script deletes or creates a cluster.
for t in $TARGETS; do
  case "$t" in
    ingress-nginx | envoy-gateway | istio | traefik | linkerd) ;;
    *) echo "unknown target: $t (one of: ingress-nginx envoy-gateway istio traefik linkerd)" >&2; exit 2 ;;
  esac
done
# Check the programs before the script deletes or creates a cluster. The cleanup is not active yet.
for b in docker "$KIND" kubectl helm curl python3 timeout "$SSL"; do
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
    # Only kindest/node images that were not on the host at the start. Other jobs can pull other images.
    for i in $(docker image ls -q kindest/node | sort -u); do
      printf '%s\n' "$NODE_IMAGES_BEFORE" | grep -qx "$i" || docker rmi "$i" >/dev/null 2>&1
    done
  fi
}
trap cleanup EXIT

# ---- helpers ----
completed() { printf '%s\n' "$1" | grep '^New,.*Cipher is ' | grep -qv 'Cipher is (NONE)'; }
result_of() { # OUTPUT -> "group, protocol" or "not completed"
  if completed "$1"; then
    local g p t
    g=$(printf '%s\n' "$1" | sed -n 's/^Negotiated TLS1\.3 group: *//p' | head -n 1)
    p=$(printf '%s\n' "$1" | sed -n 's/^Protocol: *//p' | head -n 1)
    t=$(printf '%s\n' "$1" | sed -n 's/^Peer Temp Key: *//p' | head -n 1)
    echo "group=${g:-none} peer_temp_key=${t:-none} protocol=$p"
  else
    echo "not completed ($(printf '%s\n' "$1" | grep -m1 -e 'alert' -e 'error' -e 'closed' | tr -d '\r' | cut -c1-90))"
  fi
}
# trace_summary LOG: the groups of each hello message of an openssl -trace log.
trace_summary() {
  awk '
    /ClientHello, Length/ { n++; sec[n]="CH"; next }
    /ServerHello, Length/ { n++; sec[n]="SH"; next }
    /extension_type=supported_groups/ { s="sg"; next }
    /extension_type=key_share/ { s="ks"; next }
    /extension_type=/ { s=""; next }
    s=="sg" && /\([0-9]+\)$/ { sg[n]=sg[n] (sg[n]?",":"") $1; next }
    s=="ks" && /NamedGroup:/ { ks[n]=ks[n] (ks[n]?",":"") $2; next }
    END { for (i=1;i<=n;i++) { if (sec[i]=="CH") printf "ClientHello supported_groups=[%s] key_share=[%s]\n", sg[i], ks[i]; else printf "ServerHello key_share=[%s]\n", ks[i] } }
  ' "$1"
}
# probe_server LABEL PORT SNI: tests A, A2, B, C against 127.0.0.1:PORT.
probe_server() {
  local d=$OUT/$1 port=$2 sni=$3 a a2 b c
  mkdir -p "$d"
  a=$(timeout 30 "$SSL" s_client -connect "127.0.0.1:$port" -servername "$sni" -tls1_3 -groups X25519MLKEM768 </dev/null 2>&1); printf '%s\n' "$a" > "$d/server-A.txt"
  a2=$(timeout 30 "$SSL" s_client -connect "127.0.0.1:$port" -servername "$sni" -tls1_3 -groups SecP256r1MLKEM768:SecP384r1MLKEM1024:MLKEM1024 </dev/null 2>&1); printf '%s\n' "$a2" > "$d/server-A2.txt"
  b=$(timeout 30 "$SSL" s_client -connect "127.0.0.1:$port" -servername "$sni" -tls1_3 -groups X25519MLKEM768:SecP256r1MLKEM768:SecP384r1MLKEM1024:MLKEM1024:X25519:secp256r1:secp384r1 </dev/null 2>&1); printf '%s\n' "$b" > "$d/server-B.txt"
  c=$(timeout 30 "$SSL" s_client -connect "127.0.0.1:$port" -servername "$sni" -tls1_2 </dev/null 2>&1); printf '%s\n' "$c" > "$d/server-C.txt"
  log "$1 server test A  (X25519MLKEM768 only): $(result_of "$a")"
  log "$1 server test A2 (other ML-KEM groups): $(result_of "$a2")"
  log "$1 server test B  (ML-KEM first, then classical): $(result_of "$b")"
  log "$1 server test C  (TLS 1.2 only): $(result_of "$c")"
}
# pf_start NAMESPACE TARGET LOCAL:REMOTE ...: start a port-forward in the background. Sets PF_PID.
pf_start() {
  kubectl -n "$1" port-forward "$2" "${@:3}" > "$OUT/pf-$$.log" 2>&1 &
  PF_PID=$!
  PFPIDS="$PFPIDS $PF_PID"
  sleep 3
}
pf_stop() { kill "$1" 2>/dev/null; wait "$1" 2>/dev/null; }
# upstream_probe LABEL URL HOSTHEADER-HOSTPORT: one request through the data plane, then read the origin trace.
upstream_probe() { # LABEL PORT HOST
  local d=$OUT/$1 t code
  mkdir -p "$d"
  t=$(date -u +%Y-%m-%dT%H:%M:%SZ)
  code=$(curl -sk -m 20 --resolve "$3:$2:127.0.0.1" -o "$d/upstream-body.txt" -w '%{http_code}' "https://$3:$2/" 2>&1)
  sleep 1
  kubectl -n lab logs deploy/origin --since-time="$t" > "$d/origin-trace.txt" 2>&1
  log "$1 upstream: HTTP status through the data plane: $code"
  trace_summary "$d/origin-trace.txt" | sed "s/^/$1 upstream: /" | tee -a "$OUT/summary.txt"
  grep -e '^Shared groups' -e 'Protocol  :' "$d/upstream-body.txt" | tr -s ' ' | sed "s/^/$1 upstream (origin status page): /" | tee -a "$OUT/summary.txt"
}
helm_install() { # NAME CHART NAMESPACE args... (runs helm upgrade --install, waits)
  local n=$1 c=$2 ns=$3; shift 3
  helm upgrade --install "$n" "$c" -n "$ns" --create-namespace --wait --timeout 400s "$@" > "$OUT/helm-$n.log" 2>&1 || log "helm $n: failed: $(tail -3 "$OUT/helm-$n.log" | tr '\n' ' ')"
}
images_of() { # NAMESPACE: container name, image and digest of each pod
  kubectl get pods -n "$1" -o json | python3 -I -c '
import json,sys
for p in json.load(sys.stdin)["items"]:
    for c in p["status"].get("initContainerStatuses", []) + p["status"].get("containerStatuses", []):
        print(c["name"], c["image"], c["imageID"].split("@")[-1])
' | sort -u | sed "s/^/image($1): /" | tee -a "$OUT/summary.txt"
}

# ---- cluster and shared objects ----
cluster_up() {
  "$KIND" version | tee -a "$OUT/summary.txt"
  "$KIND" delete cluster --name "$CLUSTER" >/dev/null 2>&1
  "$KIND" create cluster --name "$CLUSTER" --wait 120s > "$OUT/kind-create.log" 2>&1 || { log "kind create cluster failed: $(tail -5 "$OUT/kind-create.log" | tr '\n' ' ')"; exit 1; }
  kubectl get nodes -o wide | tee -a "$OUT/summary.txt"
  "$SSL" version | tee "$OUT/host-openssl.txt"
  "$SSL" req -x509 -newkey ec -pkeyopt ec_paramgen_curve:prime256v1 -nodes -keyout "$W/key.pem" -out "$W/cert.pem" \
    -days 2 -subj /CN=pqlab -addext subjectAltName=DNS:pqlab,DNS:pq.test,DNS:origin.lab.svc >/dev/null 2>&1
  kubectl create ns lab >/dev/null
  kubectl -n lab create secret tls pqlab-tls --cert="$W/cert.pem" --key="$W/key.pem" >/dev/null
  kubectl apply -f - >/dev/null <<EOF
apiVersion: apps/v1
kind: Deployment
metadata: {name: origin, namespace: lab}
spec:
  replicas: 1
  selector: {matchLabels: {app: origin}}
  template:
    metadata: {labels: {app: origin}}
    spec:
      containers:
      - name: origin
        image: $ORIGIN_IMAGE
        command: [openssl, s_server, -accept, "4433", -cert, /c/tls.crt, -key, /c/tls.key, -www, -trace, -groups, "X25519MLKEM768:X25519"]
        securityContext: {runAsUser: 0}
        ports: [{containerPort: 4433}]
        volumeMounts: [{name: c, mountPath: /c}]
      volumes: [{name: c, secret: {secretName: pqlab-tls}}]
---
apiVersion: v1
kind: Service
metadata: {name: origin, namespace: lab}
spec:
  selector: {app: origin}
  ports: [{name: https, port: 4433, targetPort: 4433, appProtocol: https}]
EOF
  kubectl -n lab rollout status deploy/origin --timeout=300s >/dev/null || log "origin did not start"
  images_of lab
}

# ---- capture pod (tshark on the node) ----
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
# cap_stop LABEL: print the hellos between pods (the 10.244 pod network of kind). 6443 and 10250 are control plane noise.
cap_stop() {
  local d=$OUT/$1; mkdir -p "$d"
  sleep 2
  kubectl exec cap -- sh -c 'pkill tshark; sleep 1' >/dev/null 2>&1
  kubectl exec cap -- tshark -r /tmp/c.pcap -d tcp.port==80,tls -d tcp.port==4433,tls -d tcp.port==15008,tls -d tcp.port==4143,tls \
    -Y 'tls.handshake.type==1 || tls.handshake.type==2' -T fields -E separator=' | ' \
    -e ip.src -e ip.dst -e tcp.dstport -e tls.handshake.type -e tls.handshake.extensions.supported_version \
    -e tls.handshake.extensions_supported_group -e tls.handshake.extensions_key_share_group -e tls.handshake.extensions_server_name 2>/dev/null > "$d/hello.txt"
  # fields: src | dst | dstport | type (1 ClientHello, 2 ServerHello) | versions | supported_groups (hex) | key_share groups (decimal) | SNI
  # 0x11ec is X25519MLKEM768 (4588), 0x001d is x25519 (29), 0x0017 is secp256r1.
  grep '^10\.244' "$d/hello.txt" | grep -v -e '| 6443 ' -e '| 10250 ' | sed "s/^/$1 wire: /" | tee -a "$OUT/summary.txt"
}

# ====================================================================
# ingress-nginx (controller image, nginx + OpenSSL)
# ====================================================================
do_ingress_nginx() {
  helm repo add ingress-nginx https://kubernetes.github.io/ingress-nginx >/dev/null 2>&1; helm repo update >/dev/null 2>&1
  log "== ingress-nginx chart $V_INGRESS_NGINX"
  helm_install ingress-nginx ingress-nginx/ingress-nginx ingress-nginx --version "$V_INGRESS_NGINX" \
    --set controller.service.type=ClusterIP --set controller.admissionWebhooks.enabled=false
  images_of ingress-nginx
  kubectl apply -f - >/dev/null <<EOF
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: lab
  namespace: lab
  annotations:
    nginx.ingress.kubernetes.io/backend-protocol: "HTTPS"
spec:
  ingressClassName: nginx
  tls: [{hosts: [pqlab], secretName: pqlab-tls}]
  rules:
  - host: pqlab
    http:
      paths: [{path: /, pathType: Prefix, backend: {service: {name: origin, port: {number: 4433}}}}]
EOF
  local pod v g
  pod=$(kubectl -n ingress-nginx get pod -o name | head -n 1)
  kubectl -n ingress-nginx exec "$pod" -- nginx -V 2>&1 | grep -e '^nginx version' -e 'built with OpenSSL' | tee -a "$OUT/summary.txt"
  kubectl -n ingress-nginx exec "$pod" -- sh -c 'apk info -v 2>/dev/null | grep -e ^libssl -e ^openssl' | sed 's/^/ingress-nginx run time package: /' | tee -a "$OUT/summary.txt"
  kubectl -n ingress-nginx exec "$pod" -- grep -e ssl_ecdh_curve -e proxy_ssl_conf_command /etc/nginx/nginx.conf | sed 's/^/ingress-nginx default nginx.conf: /' | tee -a "$OUT/summary.txt"
  pf_start ingress-nginx deploy/ingress-nginx-controller 19443:443
  for v in default pq classical; do
    g=""
    [ "$v" = pq ] && g=X25519MLKEM768:X25519
    [ "$v" = classical ] && g=X25519
    if [ -n "$g" ]; then
      kubectl -n ingress-nginx patch cm ingress-nginx-controller --type merge \
        -p "{\"data\":{\"ssl-ecdh-curve\":\"$g\",\"http-snippet\":\"proxy_ssl_conf_command Groups $g;\"}}" >/dev/null
      sleep 10
      kubectl -n ingress-nginx exec "$pod" -- grep -e ssl_ecdh_curve -e proxy_ssl_conf_command /etc/nginx/nginx.conf | sed "s/^/ingress-nginx-$v nginx.conf: /" | tee -a "$OUT/summary.txt"
    fi
    probe_server "ingress-nginx-$v" 19443 "$SNI"
    upstream_probe "ingress-nginx-$v" 19443 "$SNI"
  done
  pf_stop "$PF_PID"
  kubectl delete ingress lab -n lab >/dev/null
  helm uninstall ingress-nginx -n ingress-nginx >/dev/null
}

# ====================================================================
# Envoy Gateway (Envoy proxy, BoringSSL)
# ====================================================================
eg_yaml() { # GROUPS (colon list; empty: no policy objects)
  local y="" c
  for c in ${1//:/ }; do y="$y
    - $c"; done
  cat <<EOF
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
  - backendRefs: [{name: origin, port: 4433}]
---
apiVersion: gateway.networking.k8s.io/v1
kind: BackendTLSPolicy
metadata: {name: origin-tls, namespace: lab}
spec:
  targetRefs: [{group: "", kind: Service, name: origin}]
  validation:
    hostname: pqlab
    caCertificateRefs: [{group: "", kind: ConfigMap, name: pqlab-ca}]
EOF
  if [ -n "$1" ]; then cat <<EOF
---
apiVersion: gateway.envoyproxy.io/v1alpha1
kind: EnvoyProxy
metadata: {name: ep, namespace: envoy-gateway-system}
spec:
  backendTLS:
    ecdhCurves:$y
---
apiVersion: gateway.envoyproxy.io/v1alpha1
kind: ClientTrafficPolicy
metadata: {name: ctp, namespace: lab}
spec:
  targetRefs: [{group: gateway.networking.k8s.io, kind: Gateway, name: gw}]
  tls:
    ecdhCurves:$y
EOF
  fi
}
do_envoy_gateway() {
  log "== envoy-gateway chart $V_ENVOY_GATEWAY"
  helm_install eg oci://docker.io/envoyproxy/gateway-helm envoy-gateway-system --version "$V_ENVOY_GATEWAY"
  kubectl -n lab create configmap pqlab-ca --from-file=ca.crt="$W/cert.pem" >/dev/null
  local v g ep
  for v in default pq classical; do
    g=""
    [ "$v" = pq ] && g=X25519MLKEM768:X25519
    [ "$v" = classical ] && g=X25519
    if [ "$v" = default ]; then
      kubectl apply -f - >/dev/null <<EOF
apiVersion: gateway.networking.k8s.io/v1
kind: GatewayClass
metadata: {name: eg}
spec: {controllerName: gateway.envoyproxy.io/gatewayclass-controller}
EOF
    else
      kubectl apply -f - >/dev/null <<EOF
apiVersion: gateway.networking.k8s.io/v1
kind: GatewayClass
metadata: {name: eg}
spec:
  controllerName: gateway.envoyproxy.io/gatewayclass-controller
  parametersRef: {group: gateway.envoyproxy.io, kind: EnvoyProxy, name: ep, namespace: envoy-gateway-system}
EOF
    fi
    eg_yaml "$g" | kubectl apply -f - >/dev/null
    if [ "$v" = default ]; then
      for _ in $(seq 1 40); do kubectl -n envoy-gateway-system get pod -l app.kubernetes.io/component=proxy -o name 2>/dev/null | grep -q . && break; sleep 3; done
      kubectl -n envoy-gateway-system wait --for=condition=Ready pod -l app.kubernetes.io/component=proxy --timeout=200s >/dev/null
      images_of envoy-gateway-system
      ep=$(kubectl -n envoy-gateway-system get pod -l app.kubernetes.io/component=proxy -o name | head -n 1)
      kubectl -n envoy-gateway-system get "$ep" -o jsonpath='{.spec.containers[0].image}{"\n"}' | sed 's/^/envoy-gateway data plane image: /' | tee -a "$OUT/summary.txt"
      pf_start envoy-gateway-system "$ep" 19443:10443 19000:19000
    fi
    sleep 15
    if [ -n "$g" ]; then
      curl -s localhost:19000/config_dump | python3 -I -c '
import json,sys
def walk(o):
    if isinstance(o,dict):
        for k,v in o.items():
            if k=="ecdh_curves": print("ecdh_curves", v)
            walk(v)
    elif isinstance(o,list):
        for v in o: walk(v)
walk(json.load(sys.stdin))' | sed "s/^/envoy-gateway-$v config_dump: /" | tee -a "$OUT/summary.txt"
    else
      curl -s localhost:19000/config_dump > "$OUT/envoy-gateway-default-config_dump.json"
      log "envoy-gateway-default config_dump: tls_params of the upstream cluster: $(python3 -I -c '
import json,sys
d=json.load(open(sys.argv[1]))
out=[]
def walk(o,path):
    if isinstance(o,dict):
        for k,v in o.items():
            if k=="tls_params" and "dynamic_active_clusters" in path: out.append(json.dumps(v))
            walk(v,path+"/"+k)
    elif isinstance(o,list):
        for v in o: walk(v,path)
walk(d,"")
print(" ".join(sorted(set(out))))' "$OUT/envoy-gateway-default-config_dump.json")"
    fi
    probe_server "envoy-gateway-$v" 19443 "$SNI"
    upstream_probe "envoy-gateway-$v" 19443 "$SNI"
  done
  pf_stop "$PF_PID"
  kubectl -n lab delete gateway gw --timeout=120s >/dev/null 2>&1
  kubectl delete gatewayclass eg --timeout=60s >/dev/null 2>&1
  kubectl -n lab delete clienttrafficpolicy ctp httproute lab backendtlspolicy origin-tls --ignore-not-found >/dev/null 2>&1
  kubectl -n envoy-gateway-system delete envoyproxy ep --ignore-not-found >/dev/null 2>&1
  helm uninstall eg -n envoy-gateway-system >/dev/null
}

# ====================================================================
# Istio: ingress gateway (Envoy), sidecar mTLS (Envoy), ambient ztunnel (Rust, rustls, aws-lc)
# ====================================================================
fresh_mesh() { # new client pods, new ztunnel pod: no pooled connection survives
  kubectl -n side delete pod -l app=cli --wait=false >/dev/null
  kubectl -n amb delete pod -l app=cli --wait=false >/dev/null
  kubectl -n istio-system rollout restart ds/ztunnel >/dev/null
  kubectl -n istio-system rollout status ds/ztunnel --timeout=150s >/dev/null
  kubectl -n side rollout status deploy/cli --timeout=150s >/dev/null
  kubectl -n amb rollout status deploy/cli --timeout=150s >/dev/null
  sleep 5
}
probe_ztunnel() { # LABEL: ztunnel inbound (HBONE, port 15008) of the web pod in namespace amb. A reset kills the port-forward, so each test has its own.
  local d=$OUT/$1 o pid
  mkdir -p "$d"
  LABEL_ZT=$1
  one() { # NAME openssl-args...
    local name=$1; shift
    kubectl -n amb port-forward deploy/web 19008:15008 >/dev/null 2>&1 & pid=$!
    sleep 2
    o=$(timeout 30 "$SSL" s_client -connect 127.0.0.1:19008 -servername web.amb.svc "$@" </dev/null 2>&1)
    printf '%s\n' "$o" > "$d/server-$name.txt"
    pf_stop "$pid"
    log "$LABEL_ZT server test $name: $(result_of "$o")"
  }
  one A -tls1_3 -groups X25519MLKEM768
  one A2 -tls1_3 -groups SecP256r1MLKEM768:SecP384r1MLKEM1024:MLKEM1024
  one B -tls1_3 -groups X25519MLKEM768:SecP256r1MLKEM768:SecP384r1MLKEM1024:MLKEM1024:X25519:secp256r1:secp384r1
  one C -tls1_2
}
istio_variant() { # LABEL
  local label=$1 gp t
  fresh_mesh
  gp=$(kubectl -n istio-ingress get pod -o name | head -n 1)
  pf_start istio-ingress "$gp" 19443:443
  probe_server "$label-gateway" 19443 "$MESH_SNI"
  upstream_probe "$label-gateway" 19443 "$MESH_SNI"
  pf_stop "$PF_PID"
  probe_ztunnel "$label-ztunnel"
  t=$(date -u +%Y-%m-%dT%H:%M:%SZ)
  cap_start
  kubectl exec -n side deploy/cli -c cli -- curl -s -m 10 -o /dev/null -w "$label sidecar -> origin (DestinationRule SIMPLE) http=%{http_code}\n" http://origin-mesh.lab:4433/ | tee -a "$OUT/summary.txt"
  kubectl exec -n side deploy/cli -c cli -- curl -s -m 10 -o /dev/null -w "$label sidecar -> sidecar http=%{http_code}\n" http://web.side/ | tee -a "$OUT/summary.txt"
  kubectl exec -n amb deploy/cli -c cli -- curl -s -m 10 -o /dev/null -w "$label ambient (ztunnel) http=%{http_code}\n" http://web.amb/ | tee -a "$OUT/summary.txt"
  cap_stop "$label-mesh"
  kubectl -n lab logs deploy/origin --since-time="$t" > "$OUT/$label-mesh-origin-trace.txt" 2>&1
  trace_summary "$OUT/$label-mesh-origin-trace.txt" | sed "s/^/$label sidecar -> origin trace: /" | tee -a "$OUT/summary.txt"
}
istiod_set() { # args for helm: the istiod values of one variant
  helm upgrade --install istiod istio/istiod -n istio-system --version "$V_ISTIO" --reset-values --set profile=ambient "$@" --wait --timeout 300s > "$OUT/helm-istiod.log" 2>&1 \
    || log "helm istiod failed: $(tail -3 "$OUT/helm-istiod.log" | tr '\n' ' ')"
  sleep 10
}
ztunnel_set() {
  helm upgrade --install ztunnel istio/ztunnel -n istio-system --version "$V_ISTIO" --reset-values "$@" --wait --timeout 300s > "$OUT/helm-ztunnel.log" 2>&1 \
    || log "helm ztunnel failed: $(tail -3 "$OUT/helm-ztunnel.log" | tr '\n' ' ')"
  kubectl -n istio-system rollout status ds/ztunnel --timeout=150s >/dev/null
}
do_istio() {
  helm repo add istio https://istio-release.storage.googleapis.com/charts >/dev/null 2>&1; helm repo update >/dev/null 2>&1
  log "== istio charts $V_ISTIO (ambient profile, sidecar injection in namespace side)"
  helm_install istio-base istio/base istio-system --version "$V_ISTIO"
  helm_install istiod istio/istiod istio-system --version "$V_ISTIO" --set profile=ambient
  helm_install istio-cni istio/cni istio-system --version "$V_ISTIO" --set profile=ambient
  helm_install ztunnel istio/ztunnel istio-system --version "$V_ISTIO"
  helm_install istio-ingress istio/gateway istio-ingress --version "$V_ISTIO" --set service.type=ClusterIP
  kubectl -n istio-ingress create secret tls pqlab-tls --cert="$W/cert.pem" --key="$W/key.pem" >/dev/null
  local ns
  kubectl apply -f - >/dev/null <<EOF
apiVersion: v1
kind: Namespace
metadata: {name: side, labels: {istio-injection: enabled}}
---
apiVersion: v1
kind: Namespace
metadata: {name: amb, labels: {istio.io/dataplane-mode: ambient}}
---
apiVersion: v1
kind: Service
metadata: {name: origin-mesh, namespace: lab}
spec:
  selector: {app: origin}
  ports: [{name: http, port: 4433, targetPort: 4433, appProtocol: http}]
---
apiVersion: networking.istio.io/v1
kind: DestinationRule
metadata: {name: origin-mesh, namespace: lab}
spec:
  host: origin-mesh.lab.svc.cluster.local
  trafficPolicy:
    tls: {mode: SIMPLE, sni: pqlab, insecureSkipVerify: true}
EOF
  for ns in side amb; do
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
  done
  kubectl apply -f - >/dev/null <<EOF
apiVersion: networking.istio.io/v1
kind: Gateway
metadata: {name: gw, namespace: istio-ingress}
spec:
  selector: {istio: ingress}
  servers:
  - port: {number: 443, name: https, protocol: HTTPS}
    hosts: ["$MESH_SNI"]
    tls: {mode: SIMPLE, credentialName: pqlab-tls}
---
apiVersion: networking.istio.io/v1
kind: VirtualService
metadata: {name: lab, namespace: istio-ingress}
spec:
  hosts: ["$MESH_SNI"]
  gateways: [gw]
  http:
  - route: [{destination: {host: origin-mesh.lab.svc.cluster.local, port: {number: 4433}}}]
EOF
  for ns in side amb; do
    kubectl -n $ns rollout status deploy/web --timeout=300s >/dev/null
    kubectl -n $ns rollout status deploy/cli --timeout=300s >/dev/null
  done
  images_of istio-system; images_of istio-ingress; images_of side
  kubectl -n istio-ingress exec "$(kubectl -n istio-ingress get pod -o name | head -n 1)" -- pilot-agent request GET server_info 2>/dev/null | grep -m1 '"version"' | sed 's/^/istio gateway Envoy: /' | tee -a "$OUT/summary.txt"
  kubectl -n istio-system exec ds/ztunnel -- /usr/local/bin/ztunnel version 2>&1 | head -n 1 | sed 's/^/ztunnel: /' | tee -a "$OUT/summary.txt"
  cap_up

  log "== istio variant default"
  istio_variant istio-default
  log "== istio variant tlsdefaults: meshConfig.tlsDefaults.ecdhCurves = X25519MLKEM768, X25519"
  istiod_set --set "meshConfig.tlsDefaults.ecdhCurves={X25519MLKEM768,X25519}"
  kubectl -n istio-system get cm istio -o jsonpath='{.data.mesh}' | grep -A3 tlsDefaults | sed 's/^/istio-tlsdefaults mesh config: /' | tee -a "$OUT/summary.txt"
  istio_variant istio-tlsdefaults
  log "== istio variant pqc-istiod: COMPLIANCE_POLICY=pqc on istiod"
  istiod_set --set env.COMPLIANCE_POLICY=pqc
  kubectl -n istio-system get deploy istiod -o jsonpath='{.spec.template.spec.containers[0].env}{"\n"}' | sed 's/^/istio-pqc-istiod istiod env: /' | tee -a "$OUT/summary.txt"
  istio_variant istio-pqc-istiod
  log "== istio variant pqc-all: COMPLIANCE_POLICY=pqc on istiod and on ztunnel"
  ztunnel_set --set env.COMPLIANCE_POLICY=pqc
  istio_variant istio-pqc-all
}

# ====================================================================
# Traefik as a Kubernetes ingress (Go)
# ====================================================================
do_traefik() {
  helm repo add traefik https://traefik.github.io/charts >/dev/null 2>&1; helm repo update >/dev/null 2>&1
  log "== traefik chart $V_TRAEFIK"
  helm_install traefik traefik/traefik traefik --version "$V_TRAEFIK"
  images_of traefik
  kubectl -n traefik exec deploy/traefik -- traefik version 2>&1 | grep -e '^Version' -e '^Go version' | tee -a "$OUT/summary.txt"
  kubectl apply -f - >/dev/null <<EOF
apiVersion: traefik.io/v1alpha1
kind: ServersTransport
metadata: {name: insecure, namespace: lab}
spec: {insecureSkipVerify: true}
---
apiVersion: traefik.io/v1alpha1
kind: TLSOption
metadata: {name: pqopt, namespace: lab}
spec: {curvePreferences: [X25519MLKEM768, X25519]}
---
apiVersion: traefik.io/v1alpha1
kind: TLSOption
metadata: {name: classical, namespace: lab}
spec: {curvePreferences: [X25519]}
---
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: lab-tr
  namespace: lab
  annotations:
    traefik.ingress.kubernetes.io/router.entrypoints: websecure
    traefik.ingress.kubernetes.io/router.tls: "true"
spec:
  ingressClassName: traefik
  tls: [{hosts: [pqlab], secretName: pqlab-tls}]
  rules:
  - host: pqlab
    http:
      paths: [{path: /, pathType: Prefix, backend: {service: {name: origin, port: {number: 4433}}}}]
EOF
  kubectl -n lab annotate svc origin traefik.ingress.kubernetes.io/service.serverstransport=lab-insecure@kubernetescrd --overwrite >/dev/null
  pf_start traefik "$(kubectl -n traefik get pod -o name | head -n 1)" 19443:8443
  sleep 5
  local v
  for v in default pqopt classical; do
    if [ "$v" != default ]; then
      kubectl -n lab annotate ing lab-tr "traefik.ingress.kubernetes.io/router.tls.options=lab-$v@kubernetescrd" --overwrite >/dev/null
      sleep 6
    fi
    probe_server "traefik-$v" 19443 "$SNI"
    upstream_probe "traefik-$v" 19443 "$SNI"
  done
  pf_stop "$PF_PID"
  kubectl -n lab annotate svc origin traefik.ingress.kubernetes.io/service.serverstransport- >/dev/null
  kubectl delete ingress lab-tr -n lab >/dev/null
  helm uninstall traefik -n traefik >/dev/null
}

# ====================================================================
# Linkerd (linkerd2-proxy, Rust, rustls with aws-lc-rs)
# ====================================================================
probe_linkerd() { # LABEL: the openssl client runs in the origin pod (OpenSSL 3.5) and calls the pod IP of web, port 4143
  local d=$OUT/$1 ip o
  mkdir -p "$d"
  ip=$(kubectl -n lk get pod -l app=web -o jsonpath='{.items[0].status.podIP}')
  lk_one() { # NAME openssl-args...
    local name=$1; shift
    o=$(kubectl -n lab exec deploy/origin -- timeout 30 openssl s_client -connect "$ip:4143" -servername default.lk.serviceaccount.identity.linkerd.cluster.local "$@" </dev/null 2>&1)
    printf '%s\n' "$o" > "$d/server-$name.txt"
    log "$LABEL_LK server test $name: $(result_of "$o")"
  }
  LABEL_LK=$1
  lk_one A -tls1_3 -groups X25519MLKEM768
  lk_one A2 -tls1_3 -groups SecP256r1MLKEM768:SecP384r1MLKEM1024:MLKEM1024
  lk_one B -tls1_3 -groups X25519MLKEM768:SecP256r1MLKEM768:SecP384r1MLKEM1024:MLKEM1024:X25519:secp256r1:secp384r1
  lk_one C -tls1_2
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
  kubectl create ns lk >/dev/null
  kubectl annotate ns lk linkerd.io/inject=enabled >/dev/null
  kubectl apply -f - >/dev/null <<EOF
apiVersion: apps/v1
kind: Deployment
metadata: {name: web, namespace: lk}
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
metadata: {name: web, namespace: lk}
spec:
  selector: {app: web}
  ports: [{name: http, port: 80, targetPort: 80}]
---
apiVersion: apps/v1
kind: Deployment
metadata: {name: cli, namespace: lk}
spec:
  replicas: 1
  selector: {matchLabels: {app: cli}}
  template:
    metadata: {labels: {app: cli}}
    spec:
      containers: [{name: cli, image: "curlimages/curl:latest", command: [sleep, infinity]}]
EOF
  kubectl -n lk rollout status deploy/web --timeout=300s >/dev/null
  kubectl -n lk rollout status deploy/cli --timeout=300s >/dev/null
  images_of lk
  kubectl -n lk exec deploy/web -c linkerd-proxy -- /usr/lib/linkerd/linkerd2-proxy --version 2>&1 | grep -m1 release | sed 's/^/linkerd proxy: /' | tee -a "$OUT/summary.txt"
  kubectl get pod cap >/dev/null 2>&1 || cap_up
  log "== linkerd default (no setting exists in the chart for key exchange groups)"
  cap_start
  kubectl exec -n lk deploy/cli -c cli -- curl -s -m 10 -o /dev/null -w "linkerd-default proxy -> proxy http=%{http_code}\n" http://web.lk/ | tee -a "$OUT/summary.txt"
  cap_stop linkerd-default
  probe_linkerd linkerd-default
}

# ---- run ----
cluster_up
for t in $TARGETS; do
  case "$t" in
    ingress-nginx) do_ingress_nginx ;;
    envoy-gateway) do_envoy_gateway ;;
    istio) do_istio ;;
    traefik) do_traefik ;;
    linkerd) do_linkerd ;;
    *) echo "unknown target: $t" >&2 ;;
  esac
done
log "done"
