source /opt/lab/tasks/lib.sh
kubectl delete ns vigil --ignore-not-found >/dev/null
course 13
falco_reset
kubectl create ns vigil >/dev/null
# Each entry: name|command. Only two of them do something the rules must report.
for x in \
  'inventory|while true; do cat /etc/ssh/ssh_host_ed25519_key.pub > /dev/null; sleep 4; done' \
  'supervisor|while true; do sleep 600 & kill -TERM $!; wait; sleep 4; done' \
  'clock|while true; do cat /etc/hostname > /dev/null; sleep 4; done'; do
n=${x%%|*}
kubectl apply -f - >/dev/null <<YAML
apiVersion: apps/v1
kind: Deployment
metadata: {name: $n, namespace: vigil}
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
        command: ["sh", "-c", "${x#*|}"]
        volumeMounts:
        - {name: ssh, mountPath: /etc/ssh, readOnly: true}
      volumes:
      - name: ssh
        hostPath: {path: /etc/ssh, type: Directory}
YAML
done
for n in inventory supervisor clock; do kubectl -n vigil rollout status deploy/$n --timeout=180s || die "$n did not start"; done
echo "Task 13 is ready. Start with: ./lab.sh ssh cks-cp"
