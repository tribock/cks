#!/usr/bin/env bash
# Runs as root on the control plane. Set CALICO_VERSION, or CILIUM_VERSION and CILIUM_CLI_VERSION.
set -euo pipefail
kubeadm init --kubernetes-version "$K8S_VERSION" --apiserver-advertise-address "$NODE_IP" --pod-network-cidr 10.244.0.0/16
install -d -o candidate -g candidate /home/candidate/.kube
install -o candidate -g candidate -m 600 /etc/kubernetes/admin.conf /home/candidate/.kube/config
export KUBECONFIG=/etc/kubernetes/admin.conf
if [[ -n ${CILIUM_VERSION:-} ]]; then
  tmp=$(mktemp -d); f=cilium-linux-amd64.tar.gz
  url=https://github.com/cilium/cilium-cli/releases/download/$CILIUM_CLI_VERSION
  curl -fsSL --retry 3 -o "$tmp/$f" "$url/$f"
  curl -fsSL --retry 3 -o "$tmp/$f.sha256sum" "$url/$f.sha256sum"
  (cd "$tmp" && sha256sum -c --quiet "$f.sha256sum")
  tar -C /usr/local/bin --no-same-owner -xzf "$tmp/$f" cilium
  rm -rf "$tmp"
  kubectl taint node --all node-role.kubernetes.io/control-plane:NoSchedule-
  # The default Pod network 10.0.0.0/8 would overlap with the networks of the VM.
  cilium install --version "$CILIUM_VERSION" --set operator.replicas=1 --set ipam.operator.clusterPoolIPv4PodCIDRList=10.244.0.0/16
  cilium status --wait --wait-duration 8m >/dev/null
else
  curl -fsSL "https://raw.githubusercontent.com/projectcalico/calico/$CALICO_VERSION/manifests/calico.yaml" -o /root/calico.yaml
  kubectl apply -f /root/calico.yaml
  # The first NIC (NAT) has the same address on both VMs, so pin Calico to the second one.
  kubectl -n kube-system set env ds/calico-node IP_AUTODETECTION_METHOD=cidr=10.77.0.0/24
  # Pods may land on both nodes, so it matters where an AppArmor profile is loaded.
  kubectl taint node cks-cp node-role.kubernetes.io/control-plane:NoSchedule- || true
fi
cat >> /home/candidate/.bashrc <<'EOF'
source <(kubectl completion bash)
alias k=kubectl
complete -o default -F __start_kubectl k
EOF
