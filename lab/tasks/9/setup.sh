source /opt/lab/tasks/lib.sh
kubectl delete ns fleet depot --ignore-not-found --wait=false >/dev/null
kubectl delete ns fraud --ignore-not-found >/dev/null
course 9
falco_reset
kubectl create ns fraud >/dev/null
kubectl -n fraud create secret generic bank-api --from-literal=api.key=not-a-real-key >/dev/null
kubectl apply -f - >/dev/null <<'YAML'
apiVersion: apps/v1
kind: Deployment
metadata: {name: fraud-scan, namespace: fraud}
spec:
  replicas: 1
  selector:
    matchLabels: {app: fraud-scan}
  template:
    metadata:
      labels: {app: fraud-scan}
    spec:
      terminationGracePeriodSeconds: 1
      nodeSelector: {kubernetes.io/hostname: cks-node1}
      containers:
      - name: scanner
        image: alpine:3.22
        command: ["sleep", "infinity"]
        volumeMounts:
        - {name: bank, mountPath: /etc/bank, readOnly: true}
      volumes:
      - name: bank
        secret: {secretName: bank-api}
YAML
kubectl -n fraud rollout status deploy/fraud-scan --timeout=180s || die "fraud-scan did not start"
echo "Task 9 is ready. Start with: ./lab.sh ssh cks-cp"
