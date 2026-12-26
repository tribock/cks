source /opt/lab/tasks/lib.sh
kubectl delete ns identity --ignore-not-found >/dev/null
course 10
kubectl create ns identity >/dev/null
cat > /opt/course/10/pod.yaml <<'YAML'
apiVersion: v1
kind: Pod
metadata:
  name: doc-portal
  namespace: identity
  labels:
    app: doc-portal
spec:
  terminationGracePeriodSeconds: 1
  containers:
  - name: web
    image: nginx:1.28
    ports:
    - containerPort: 80
  - name: heartbeat
    image: busybox:1.37
    command: ["sh", "-c", "while true; do date > /tmp/heartbeat; sleep 5; done"]
YAML
kubectl apply -f /opt/course/10/pod.yaml >/dev/null
kubectl -n identity wait --for=condition=Ready pod/doc-portal --timeout=180s || die "doc-portal did not start"
echo "Task 10 is ready. Start with: ./lab.sh ssh cks-cp"
