# Shared helpers; runs on cks-cp as candidate.
set -uo pipefail
N1="ssh -n cks-node1"
FAILS=0
ok()   { printf '  \033[32mPASS\033[0m %s\n' "$1"; }
bad()  { printf '  \033[31mFAIL\033[0m %s\n' "$1"; FAILS=$((FAILS+1)); }
t()    { local d=$1; shift; if "$@" >/dev/null 2>&1; then ok "$d"; else bad "$d"; fi; }  # t "text" command...
finish() { echo; if [[ $FAILS == 0 ]]; then echo "All checks passed."; else echo "$FAILS check(s) failed."; exit 1; fi; }
course() { sudo mkdir -p "/opt/course/$1"; sudo find "/opt/course/$1" -mindepth 1 -delete; sudo chown -R candidate: /opt/course; }
running_pod() { kubectl -n "$1" get pod -l "app=$2" --field-selector=status.phase=Running -o jsonpath='{.items[0].metadata.name}'; }
profile_mode() { $N1 "sudo aa-status --json" | jq -r --arg p "$1" '.profiles[$p] // "not loaded"'; }
falco_reset() { $N1 "test -f /opt/lab/falco.yaml.orig || sudo cp /etc/falco/falco.yaml /opt/lab/falco.yaml.orig; sudo cp /opt/lab/falco.yaml.orig /etc/falco/falco.yaml; sudo cp /opt/lab/falco_rules.local.yaml.orig /etc/falco/falco_rules.local.yaml; sudo rm -f /etc/falco/rules.d/platform.yaml; date '+%F %T' | sudo tee /opt/lab/start >/dev/null; sudo systemctl reset-failed falco-modern-bpf 2>/dev/null; sudo systemctl restart falco-modern-bpf"; }
falco_log() { $N1 'sudo journalctl -u falco-modern-bpf -o cat --no-pager --since "$(cat /opt/lab/start)"'; }
die()  { echo "$1" >&2; exit 1; }
# Installs Gatekeeper on first use. Shared by tasks 7, 14 and 15.
gatekeeper_up() {
  local f d
  if ! kubectl -n gatekeeper-system rollout status deploy/gatekeeper-controller-manager --timeout=5s >/dev/null 2>&1; then
    echo "Installing Gatekeeper $GATEKEEPER_VERSION; this takes a minute"
    f=$(mktemp)
    curl -fsSL --retry 3 -o "$f" "https://raw.githubusercontent.com/open-policy-agent/gatekeeper/$GATEKEEPER_VERSION/deploy/gatekeeper.yaml" || die "Could not download Gatekeeper"
    # One replica is enough here and saves memory.
    sed -i 's/^  replicas: 3$/  replicas: 1/' "$f"
    kubectl apply --server-side -f "$f" >/dev/null || die "Could not install Gatekeeper"
    rm -f "$f"
    for d in gatekeeper-controller-manager gatekeeper-audit; do kubectl -n gatekeeper-system rollout status deploy/$d --timeout=240s || die "Gatekeeper did not start"; done
  fi
}
