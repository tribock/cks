source /opt/lab/tasks/lib.sh
kubectl delete ns depot --ignore-not-found --wait=false >/dev/null
kubectl delete ns fleet --ignore-not-found >/dev/null
course 3
falco_reset
kubectl create ns fleet >/dev/null
for d in apollo:/dev/zero hermes:/dev/mem zephyr:/dev/urandom; do
n=${d%%:*}
kubectl -n fleet create configmap "$n-run" --from-literal=run.sh="while true; do head -c 1 ${d##*:} > /dev/null; sleep 5; done" >/dev/null
kubectl apply -f - >/dev/null <<EOF
apiVersion: apps/v1
kind: Deployment
metadata: {name: $n, namespace: fleet}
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
        image: busybox:1.37
        command: ["sh", "/opt/run.sh"]
        securityContext: {privileged: true}
        volumeMounts:
        - {name: run, mountPath: /opt}
      volumes:
      - name: run
        configMap: {name: $n-run}
EOF
done
for n in apollo hermes zephyr; do kubectl -n fleet rollout status deploy/$n --timeout=180s; done
echo "Task 3 is ready. Start with: ./lab.sh ssh cks-cp"
