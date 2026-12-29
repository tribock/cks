#!/usr/bin/env bash
# CKS practice lab: a 2-node kubeadm cluster in VirtualBox.
# Needs no sudo and never touches your ~/.kube/config.
set -euo pipefail

K8S_VERSION=1.37.4
CALICO_VERSION=v3.33.1
FALCO_VERSION=0.45.2
# Installed by the setup of tasks 5, 6, 7, 14 and 15 when first needed.
COSIGN_VERSION=v3.1.7
ISTIO_VERSION=1.32.2
GATEKEEPER_VERSION=v3.24.0
# Used only by the separate cluster for task 12.
CILIUM_VERSION=1.20.6
CILIUM_CLI_VERSION=v0.20.3
CP_MEM=3072
NODE_MEM=2560

HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
STATE=$HERE/.state
KEY=$STATE/id_ed25519
IMG_URL=https://cloud-images.ubuntu.com/noble/current
NODES=(cks-cp cks-node1)
CILIUM_NODE=cks-cilium  # a cluster of its own, created by the first './lab.sh task 12'

ip_of()   { case $1 in cks-cp) echo 10.77.0.10 ;; cks-node1) echo 10.77.0.11 ;; cks-cilium) echo 10.77.0.20 ;; esac; }
port_of() { case $1 in cks-cp) echo 2210 ;; cks-node1) echo 2211 ;; cks-cilium) echo 2212 ;; esac; }
mem_of()  { [[ $1 == cks-node1 ]] && echo "$NODE_MEM" || echo "$CP_MEM"; }
exists()  { VBoxManage showvminfo "$1" >/dev/null 2>&1; }
running() { VBoxManage list runningvms | grep -q "^\"$1\" "; }
say()     { printf '\n\033[1;36m==> %s\033[0m\n' "$*"; }
rssh()    { local n=$1; shift; ssh -F "$STATE/ssh_config" "$n" "$@"; }

write_ssh_config() {
  local n
  : > "$STATE/ssh_config"
  for n in "${NODES[@]}" "$CILIUM_NODE"; do cat >> "$STATE/ssh_config" <<EOF
Host $n
  HostName 127.0.0.1
  Port $(port_of "$n")
  User candidate
  IdentityFile "$KEY"
  IdentitiesOnly yes
  StrictHostKeyChecking no
  UserKnownHostsFile /dev/null
  LogLevel ERROR
EOF
  done
}

get_image() {
  local f=noble-server-cloudimg-amd64.vmdk
  [[ -f $STATE/base.vdi ]] && return
  say "Downloading the Ubuntu 24.04 cloud image"
  curl -fL --no-progress-meter -o "$STATE/$f" "$IMG_URL/$f"
  curl -fsSL "$IMG_URL/SHA256SUMS" | grep "[ *]$f\$" | (cd "$STATE" && sha256sum -c -)
  VBoxManage clonemedium disk "$STATE/$f" "$STATE/base.vdi" --format VDI
  VBoxManage closemedium disk "$STATE/$f" 2>/dev/null || true
  rm -f "${STATE:?}/${f:?}"
}

make_seed() { # cloud-init config disk
  local n=$1 d=$STATE/$1
  mkdir -p "$d/seed"
  cat > "$d/seed/meta-data" <<EOF
instance-id: $n-$(date +%s)
local-hostname: $n
EOF
  cat > "$d/seed/network-config" <<EOF
version: 2
ethernets:
  enp0s3: {dhcp4: true}
  enp0s8: {addresses: [$(ip_of "$n")/24]}
EOF
  cat > "$d/seed/user-data" <<EOF
#cloud-config
users:
  - name: candidate
    shell: /bin/bash
    sudo: ALL=(ALL) NOPASSWD:ALL
    ssh_authorized_keys: ["$(cat "$KEY.pub")"]
write_files:
  - path: /etc/hosts
    content: |
      127.0.0.1 localhost
      10.77.0.10 cks-cp
      10.77.0.11 cks-node1
EOF
  genisoimage -quiet -output "$d/seed.iso" -V cidata -J -r \
    "$d/seed/meta-data" "$d/seed/network-config" "$d/seed/user-data"
}

make_vm() {
  local n=$1 d=$STATE/$1
  mkdir -p "$d"
  make_seed "$n"
  say "Creating VM $n"
  VBoxManage clonemedium disk "$STATE/base.vdi" "$d/disk.vdi"
  VBoxManage modifymedium disk "$d/disk.vdi" --resize 25600
  VBoxManage createvm --name "$n" --ostype Ubuntu_64 --register --basefolder "$STATE/vms"
  VBoxManage modifyvm "$n" --memory "$(mem_of "$n")" --cpus 2 --graphicscontroller vmsvga --audio-enabled off \
    --nic1 nat --natpf1 "ssh,tcp,127.0.0.1,$(port_of "$n"),,22" --natdnshostresolver1 on \
    --nic2 intnet --intnet2 ckslab \
    --uart1 0x3F8 4 --uartmode1 file "$d/console.log"
  VBoxManage storagectl "$n" --name sata --add sata --portcount 2
  VBoxManage storageattach "$n" --storagectl sata --port 0 --device 0 --type hdd --medium "$d/disk.vdi"
  VBoxManage storageattach "$n" --storagectl sata --port 1 --device 0 --type dvddrive --medium "$d/seed.iso"
}

wait_ssh() {
  local n=$1
  for _ in $(seq 90); do
    rssh "$n" -o ConnectTimeout=3 true 2>/dev/null </dev/null && return
    sleep 2
  done
  echo "$n did not come up; see $STATE/$n/console.log" >&2; exit 1
}

wait_ready() { # [control plane]
  local cp=${1:-cks-cp}
  for _ in $(seq 60); do
    rssh "$cp" 'kubectl wait --for=condition=Ready node --all --timeout=5s' >/dev/null 2>&1 </dev/null && return
    sleep 3
  done
  echo "Nodes are not Ready; look at: ./lab.sh ssh $cp kubectl get nodes" >&2; exit 1
}

start() {
  for n in "${NODES[@]}"; do
    exists "$n" || { echo "No VM $n. Run: ./lab.sh create" >&2; exit 1; }
    running "$n" || VBoxManage startvm "$n" --type headless
  done
  for n in "${NODES[@]}"; do wait_ssh "$n"; done
}

need_tools() {
  local t
  for t in VBoxManage genisoimage curl ssh ssh-keygen sha256sum; do
    command -v $t >/dev/null || { echo "missing tool: $t" >&2; exit 1; }
  done
}

install_node() {
  local n=$1
  say "Installing containerd and Kubernetes $K8S_VERSION on $n"
  rssh "$n" 'cloud-init status --wait >/dev/null || true' </dev/null
  rssh "$n" "sudo K8S_VERSION=$K8S_VERSION NODE_IP=$(ip_of "$n") bash -s" < "$HERE/provision-node.sh"
}

# The cluster for task 12. It has one node and runs Cilium instead of Calico.
cilium_up() {
  local n=$CILIUM_NODE
  if ! exists "$n"; then
    need_tools
    [[ -f $KEY ]] || { echo "No lab yet. Run: ./lab.sh create" >&2; exit 1; }
    say "Task 12 needs its own cluster. Creating it takes about 10 minutes, only this once"
    write_ssh_config
    get_image
    make_vm "$n"
  fi
  running "$n" || VBoxManage startvm "$n" --type headless
  wait_ssh "$n"
  if ! rssh "$n" 'test -e /opt/lab/cilium-ready' </dev/null; then
    if rssh "$n" 'sudo test -e /etc/kubernetes/admin.conf' </dev/null; then
      echo "The setup of $n was interrupted. Delete the VM and try again: ./lab.sh destroy-cilium" >&2; exit 1
    fi
    install_node "$n"
    say "Bootstrapping the cluster with Cilium $CILIUM_VERSION"
    rssh "$n" "sudo K8S_VERSION=$K8S_VERSION NODE_IP=$(ip_of "$n") CILIUM_VERSION=$CILIUM_VERSION CILIUM_CLI_VERSION=$CILIUM_CLI_VERSION bash -s" < "$HERE/provision-cp.sh"
    rssh "$n" 'sudo mkdir -p /opt/lab && sudo touch /opt/lab/cilium-ready' </dev/null
  fi
  wait_ready "$n"
}

delete_vms() {
  local n
  for n in "$@"; do
    exists "$n" || continue
    if running "$n"; then VBoxManage controlvm "$n" poweroff; sleep 3; fi
    VBoxManage unregistervm "$n" --delete
  done
}

create() {
  need_tools
  for n in "${NODES[@]}"; do
    if exists "$n"; then echo "VM $n already exists. Run './lab.sh destroy' first." >&2; exit 1; fi
  done
  mkdir -p "$STATE"
  [[ -f $KEY ]] || ssh-keygen -q -t ed25519 -N '' -C cks-lab -f "$KEY"
  write_ssh_config
  get_image
  for n in "${NODES[@]}"; do make_vm "$n"; done
  start
  for n in "${NODES[@]}"; do
    install_node "$n"
    # Lets you 'ssh cks-node1' from cks-cp, as in the exam.
    rssh "$n" 'install -m 600 /dev/stdin ~/.ssh/id_ed25519' < "$KEY"
    rssh "$n" 'printf "Host cks-*\n  StrictHostKeyChecking accept-new\n  LogLevel ERROR\n" > ~/.ssh/config' </dev/null
  done
  say "Bootstrapping the cluster"
  rssh cks-cp "sudo K8S_VERSION=$K8S_VERSION NODE_IP=$(ip_of cks-cp) CALICO_VERSION=$CALICO_VERSION bash -s" < "$HERE/provision-cp.sh"
  local join; join=$(rssh cks-cp 'sudo kubeadm token create --print-join-command' </dev/null)
  rssh cks-node1 "sudo $join" </dev/null
  say "Installing Falco $FALCO_VERSION on cks-node1"
  rssh cks-node1 "sudo FALCO_VERSION=$FALCO_VERSION bash -s" < "$HERE/provision-falco.sh"
  wait_ready
  rssh cks-cp kubectl get nodes -o wide </dev/null
  say "Lab is ready. Try: ./lab.sh task 1"
}

need_up() { # [node...]
  local n
  [[ $# -gt 0 ]] || set -- "${NODES[@]}"
  for n in "$@"; do
    running "$n" || { if [[ $n == "$CILIUM_NODE" ]]; then echo "$n is not running. Start it with: $0 task 12 (resets the task)" >&2; else echo "The lab is not running. Start it first: $0 start" >&2; fi; exit 1; }
  done
}

run_task() { # setup|check  number
  [[ ${2:-} =~ ^([1-9]|1[0-7])$ ]] || { echo "Give a task number from 1 to 17" >&2; exit 1; }
  local cp=cks-cp
  if [[ $2 == 12 ]]; then
    cp=$CILIUM_NODE
    if [[ $1 == setup ]]; then cilium_up; else need_up "$cp"; fi
  else
    need_up
  fi
  tar -C "$HERE" -cf - tasks | rssh "$cp" 'sudo mkdir -p /opt/lab && sudo tar -C /opt/lab -xf - --no-same-owner'
  rssh "$cp" "COSIGN_VERSION=$COSIGN_VERSION ISTIO_VERSION=$ISTIO_VERSION GATEKEEPER_VERSION=$GATEKEEPER_VERSION bash /opt/lab/tasks/$2/$1.sh" </dev/null
}

case ${1:-} in
  create)  create ;;
  start)   start; wait_ready; echo "Lab is up." ;;
  stop)    for n in "${NODES[@]}" "$CILIUM_NODE"; do if running "$n"; then VBoxManage controlvm "$n" acpipowerbutton; fi; done ;;
  status)
    for n in "${NODES[@]}" "$CILIUM_NODE"; do
      if ! exists "$n"; then echo "$n: not created"; elif running "$n"; then echo "$n: running"; else echo "$n: stopped"; fi
    done ;;
  ssh)     shift; n=${1:-cks-cp}; [[ $# -gt 0 ]] && shift; need_up "$n"; ssh -F "$STATE/ssh_config" "$n" "$@" ;;
  task)    run_task setup "${2:-}" ;;
  check)   run_task check "${2:-}" ;;
  destroy)
    read -rp "Delete VMs ${NODES[*]} $CILIUM_NODE and their disks? [y/N] " a; [[ $a == [yY] ]] || exit 1
    delete_vms "${NODES[@]}" "$CILIUM_NODE" ;;
  destroy-cilium)
    read -rp "Delete VM $CILIUM_NODE and its disk? The other VMs stay. [y/N] " a; [[ $a == [yY] ]] || exit 1
    delete_vms "$CILIUM_NODE" ;;
  *) echo "usage: ./lab.sh create|start|stop|status|destroy|destroy-cilium|ssh [node]|task N|check N"; exit 1 ;;
esac
