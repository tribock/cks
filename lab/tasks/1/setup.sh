source /opt/lab/tasks/lib.sh
kubectl delete ns gate --ignore-not-found >/dev/null
kubectl label node cks-node1 security- >/dev/null
$N1 'f=$(sudo grep -rl "profile restrict-app-writes" /etc/apparmor.d); [ -n "$f" ] && sudo rm -f $f; echo -n restrict-app-writes | sudo tee /sys/kernel/security/apparmor/.remove' >/dev/null 2>&1
course 1
cat > /opt/course/1/app-profile <<'EOF'
#include <tunables/global>

profile restrict-app-writes flags=(attach_disconnected,mediate_deleted) {
  #include <abstractions/base>

  file,
  network,
  capability,
  signal,

  deny /{etc,usr,var,tmp}/** wl,
}
EOF
cat > /opt/course/1/deployment.yaml <<'EOF'
apiVersion: apps/v1
kind: Deployment
metadata:
  name: gatekeeper
  namespace: gate
spec:
  replicas: 1
  selector:
    matchLabels: {app: gatekeeper}
  template:
    metadata:
      labels: {app: gatekeeper}
    spec:
      terminationGracePeriodSeconds: 1
      containers:
      - name: app
        image: busybox:1.37
        command: ["sh", "-c", "while true; do echo app; sleep 5; done"]
      - name: logger
        image: busybox:1.37
        command: ["sh", "-c", "while true; do echo logger; sleep 5; done"]
EOF
kubectl create ns gate >/dev/null
echo "Task 1 is ready. Start with: ./lab.sh ssh cks-cp"
