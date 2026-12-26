# Runs on cks-cilium.
source /opt/lab/tasks/lib.sh
# The metadata server lives in its own network namespace, so for Cilium it is a host outside the cluster.
sudo tee /usr/local/sbin/metadata-server >/dev/null <<'SH'
#!/bin/bash
set -e
ip netns del metadata 2>/dev/null || true
ip link del md-host 2>/dev/null || true
ip netns add metadata
ip link add md-host type veth peer name md-ns netns metadata
ip addr add 10.66.0.1/24 dev md-host
ip link set md-host up
ip -n metadata addr add 10.66.0.21/24 dev md-ns
ip -n metadata addr add 10.66.0.22/24 dev md-ns  # a second, harmless server
ip -n metadata link set md-ns up
ip -n metadata link set lo up
ip -n metadata route add default via 10.66.0.1
mkdir -p /srv/metadata/secret /srv/metadata/status
echo '{"node":"cks-cilium","bootstrap-token":"not-a-real-token"}' > /srv/metadata/secret/index.html
echo 'metadata server: healthy' > /srv/metadata/status/index.html
ip netns exec metadata python3 -m http.server 7071 --directory /srv/metadata/status &
exec ip netns exec metadata python3 -m http.server 7070 --directory /srv/metadata/secret
SH
sudo chmod 755 /usr/local/sbin/metadata-server
sudo tee /etc/systemd/system/metadata-server.service >/dev/null <<'UNIT'
[Unit]
Description=Metadata server for task 12
After=network-online.target
Wants=network-online.target
[Service]
ExecStart=/usr/local/sbin/metadata-server
Restart=on-failure
[Install]
WantedBy=multi-user.target
UNIT
sudo systemctl daemon-reload
sudo systemctl enable -q metadata-server
sudo systemctl restart metadata-server
kubectl delete ns orbit relay --ignore-not-found >/dev/null
course 12
for x in orbit:web orbit:probe relay:web; do
ns=${x%:*}; n=${x#*:}
kubectl create ns "$ns" --dry-run=client -o yaml | kubectl apply -f - >/dev/null
kubectl apply -f - >/dev/null <<YAML
apiVersion: v1
kind: Pod
metadata:
  name: $n
  namespace: $ns
  labels: {app: $n}
spec:
  terminationGracePeriodSeconds: 1
  containers:
  - name: nginx
    image: nginx:1.28
    ports:
    - containerPort: 80
---
apiVersion: v1
kind: Service
metadata: {name: $n, namespace: $ns}
spec:
  selector: {app: $n}
  ports:
  - port: 80
YAML
done
for ns in orbit relay; do kubectl -n $ns wait --for=condition=Ready pod --all --timeout=240s >/dev/null || die "Pods in $ns did not start"; done
for _ in $(seq 15); do curl -s -m 2 -o /dev/null http://10.66.0.21:7070 && break; sleep 1; done
kubectl -n orbit exec probe -- curl -s -m 5 -o /dev/null http://10.66.0.21:7070 || die "The metadata server does not answer"
echo "Task 12 is ready. Start with: ./lab.sh ssh cks-cilium"
