source /opt/lab/tasks/lib.sh
kubectl delete ns fleet --ignore-not-found --wait=false >/dev/null
kubectl delete ns depot --ignore-not-found >/dev/null
course 4
kubectl create ns depot >/dev/null
for d in "scribe:cat /etc/shadow" "courier:apk --version"; do
n=${d%%:*}
kubectl apply -f - >/dev/null <<EOF
apiVersion: apps/v1
kind: Deployment
metadata: {name: $n, namespace: depot}
spec:
  replicas: 1
  selector:
    matchLabels: {app: $n}
  template:
    metadata:
      labels: {app: $n}
    spec:
      terminationGracePeriodSeconds: 1
      nodeSelector: {kubernetes.io/hostname: cks-node1}
      containers:
      - name: main
        image: alpine:3.22
        command: ["sh", "-c", "while true; do ${d#*:} > /dev/null; sleep 5; done"]
EOF
done
for n in scribe courier; do kubectl -n depot rollout status deploy/$n --timeout=180s; done
falco_reset
$N1 'sudo tee /etc/falco/rules.d/platform.yaml >/dev/null <<"EOF"
- macro: package_manager_started
  condition: spawned_processes and proc.name in (package_mgmt_binaries)

- rule: Package Manager In Container
  desc: A package manager was started inside a container
  condition: package_manager_started and container
  output: Package manager started (pod=%k8s.pod.name command=%proc.cmdline)
  priority: WARN
  tags: [platform]
EOF
sudo systemctl restart falco-modern-bpf' || true
echo "Task 4 is ready. Start with: ./lab.sh ssh cks-cp"
