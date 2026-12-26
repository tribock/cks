source /opt/lab/tasks/lib.sh
kubectl delete ns scoring --ignore-not-found >/dev/null
course 8
kubectl create ns scoring >/dev/null
kubectl apply -f - >/dev/null <<'YAML'
apiVersion: apps/v1
kind: Deployment
metadata: {name: risk-engine, namespace: scoring}
spec:
  replicas: 2
  selector:
    matchLabels: {app: risk-engine}
  template:
    metadata:
      labels: {app: risk-engine}
    spec:
      hostPID: true
      terminationGracePeriodSeconds: 1
      containers:
      - name: engine
        image: busybox:1.37
        command: ["sh", "-c", "while true; do id; sleep 10; done"]
YAML
cat > /opt/course/8/debug.yaml <<'YAML'
apiVersion: v1
kind: Pod
metadata:
  name: debug
  namespace: scoring
spec:
  containers:
  - name: debug
    image: busybox:1.37
    command: ["sleep", "3600"]
    securityContext:
      privileged: true
YAML
kubectl -n scoring rollout status deploy/risk-engine --timeout=180s || die "risk-engine did not start"
echo "Task 8 is ready. Start with: ./lab.sh ssh cks-cp"
