#!/usr/bin/env bash
# Runs as root on every node.
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive
minor=${K8S_VERSION%.*}

# Ubuntu cloud images have no swap, so there is nothing to turn off.
printf 'overlay\nbr_netfilter\n' > /etc/modules-load.d/k8s.conf
modprobe -a overlay br_netfilter
cat > /etc/sysctl.d/k8s.conf <<EOF
net.bridge.bridge-nf-call-iptables = 1
net.bridge.bridge-nf-call-ip6tables = 1
net.ipv4.ip_forward = 1
EOF
sysctl -q --system

# No surprise upgrades or restarts in the middle of an exercise.
systemctl disable -q --now unattended-upgrades apt-daily.timer apt-daily-upgrade.timer || true

apt-get -q update
apt-get -qy install containerd apparmor-utils ca-certificates curl gpg jq
mkdir -p /etc/containerd /etc/apt/keyrings
containerd config default | sed 's/SystemdCgroup = false/SystemdCgroup = true/' > /etc/containerd/config.toml
systemctl restart containerd

curl -fsSL "https://pkgs.k8s.io/core:/stable:/v$minor/deb/Release.key" | gpg --batch --yes --dearmor -o /etc/apt/keyrings/kubernetes.gpg
echo "deb [signed-by=/etc/apt/keyrings/kubernetes.gpg] https://pkgs.k8s.io/core:/stable:/v$minor/deb/ /" > /etc/apt/sources.list.d/kubernetes.list
apt-get -q update
apt-get -qy install "kubelet=$K8S_VERSION-*" "kubeadm=$K8S_VERSION-*" "kubectl=$K8S_VERSION-*"
apt-mark hold kubelet kubeadm kubectl
echo "KUBELET_EXTRA_ARGS=--node-ip=$NODE_IP" > /etc/default/kubelet
echo 'runtime-endpoint: unix:///run/containerd/containerd.sock' > /etc/crictl.yaml
