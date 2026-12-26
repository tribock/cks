source /opt/lab/tasks/lib.sh
if [[ "$(istioctl version --remote=false 2>/dev/null)" != *"$ISTIO_VERSION"* ]]; then
  echo "Installing istioctl $ISTIO_VERSION on cks-cp"
  tmp=$(mktemp -d); f=istioctl-$ISTIO_VERSION-linux-amd64.tar.gz
  url=https://github.com/istio/istio/releases/download/$ISTIO_VERSION
  curl -fsSL --retry 3 -o "$tmp/$f" "$url/$f" && curl -fsSL --retry 3 -o "$tmp/$f.sha256" "$url/$f.sha256" \
    && (cd "$tmp" && sha256sum -c --quiet "$f.sha256") \
    && sudo tar -C /usr/local/bin --no-same-owner -xzf "$tmp/$f" istioctl || die "Could not install istioctl"
  rm -rf "$tmp"
fi
if ! kubectl -n istio-system rollout status deploy/istiod --timeout=5s >/dev/null 2>&1; then
  echo "Installing Istio $ISTIO_VERSION; this takes a minute"
  istioctl install -y --set profile=minimal --set values.pilot.resources.requests.memory=128Mi \
    --set values.pilot.resources.requests.cpu=50m --set values.global.proxy.resources.requests.cpu=10m \
    --set values.global.proxy.resources.requests.memory=40Mi >/tmp/istio-install.log 2>&1 || die "Could not install Istio; see /tmp/istio-install.log on cks-cp"
fi
kubectl delete ns clearing branch --ignore-not-found >/dev/null
course 6
kubectl create ns clearing >/dev/null
kubectl create ns branch >/dev/null
kubectl apply -f - >/dev/null <<'YAML'
apiVersion: apps/v1
kind: Deployment
metadata: {name: settlement, namespace: clearing}
spec:
  replicas: 1
  selector:
    matchLabels: {app: settlement}
  template:
    metadata:
      labels: {app: settlement}
    spec:
      terminationGracePeriodSeconds: 1
      containers:
      - name: web
        image: nginx:1.28
        ports:
        - containerPort: 80
---
apiVersion: v1
kind: Service
metadata: {name: settlement, namespace: clearing}
spec:
  selector: {app: settlement}
  ports:
  - {name: http, port: 80}
YAML
for x in clearing:teller branch:outsider; do
kubectl apply -f - >/dev/null <<YAML
apiVersion: apps/v1
kind: Deployment
metadata: {name: ${x#*:}, namespace: ${x%:*}}
spec:
  replicas: 1
  selector:
    matchLabels: {app: ${x#*:}}
  template:
    metadata:
      labels: {app: ${x#*:}}
    spec:
      terminationGracePeriodSeconds: 1
      containers:
      - name: main
        image: nginx:1.28
        command: ["sleep", "infinity"]
YAML
done
for x in clearing/settlement clearing/teller branch/outsider; do kubectl -n "${x%/*}" rollout status "deploy/${x#*/}" --timeout=180s || die "$x did not start"; done
echo "Task 6 is ready. Start with: ./lab.sh ssh cks-cp"
