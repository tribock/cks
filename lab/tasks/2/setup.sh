source /opt/lab/tasks/lib.sh
kubectl delete ns vault --ignore-not-found >/dev/null
course 2
$N1 'date "+%F %T" | sudo tee /opt/lab/start2 >/dev/null; sudo mkdir -p /opt/lab; sudo tee /etc/apparmor.d/ledger-guard >/dev/null <<"EOF"
#include <tunables/global>

profile ledger-guard flags=(attach_disconnected,mediate_deleted,complain) {
  #include <abstractions/base>

  file,
  network,
  capability,
  signal,
}
EOF
sudo apparmor_parser -r /etc/apparmor.d/ledger-guard'
kubectl create ns vault >/dev/null
for d in ledger:ledger-guard ledger-api:ledger-gaurd; do
kubectl apply -f - >/dev/null <<EOF
apiVersion: apps/v1
kind: Deployment
metadata:
  name: ${d%%:*}
  namespace: vault
spec:
  replicas: 1
  selector:
    matchLabels: {app: ${d%%:*}}
  template:
    metadata:
      labels: {app: ${d%%:*}}
    spec:
      terminationGracePeriodSeconds: 1
      nodeSelector: {kubernetes.io/hostname: cks-node1}
      securityContext:
        appArmorProfile:
          type: Localhost
          localhostProfile: ${d##*:}
      containers:
      - name: ledger
        image: nginx:1.28
        command: ["bash", "-c"]
        args:
        - |
          while true; do
            date >> /data/ledger.log
            cp /etc/hostname /etc/ledger-backdoor
            curl -s -m 1 http://127.0.0.1:9
            sleep 3
          done
        volumeMounts:
        - {name: data, mountPath: /data}
      volumes:
      - name: data
        emptyDir: {}
EOF
done
kubectl -n vault rollout status deploy/ledger --timeout=180s
echo "Task 2 is ready. Start with: ./lab.sh ssh cks-cp"
