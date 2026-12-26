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
