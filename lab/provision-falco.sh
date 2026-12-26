#!/usr/bin/env bash
# Runs as root on cks-node1.
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive
curl -fsSL https://falco.org/repo/falcosecurity-packages.asc | gpg --batch --yes --dearmor -o /usr/share/keyrings/falco-archive-keyring.gpg
echo "deb [signed-by=/usr/share/keyrings/falco-archive-keyring.gpg] https://download.falco.org/packages/deb stable main" > /etc/apt/sources.list.d/falcosecurity.list
apt-get -q update
FALCO_FRONTEND=noninteractive FALCO_DRIVER_CHOICE=modern_ebpf FALCOCTL_ENABLED=no apt-get -qy install "falco=$FALCO_VERSION"
apt-mark hold falco
mkdir -p /etc/falco/rules.d /opt/lab
cp /etc/falco/falco_rules.local.yaml /opt/lab/falco_rules.local.yaml.orig
