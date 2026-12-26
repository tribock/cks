# Runs on cks-cilium.
source /opt/lab/tasks/lib.sh
exec 2>/dev/null  # failed lookups show up as FAIL lines
c=$(kubectl -n orbit get ciliumnetworkpolicies.cilium.io default -o json)
t "CiliumNetworkPolicy default exists in Namespace orbit" [ -n "$c" ]
t "Cilium accepted the policy" jq -e '[.status.conditions[]? | select(.type == "Valid" and .status == "True")] | length == 1' <<<"$c"
# All calls run at the same time, because blocked ones need the full timeout.
call() { # name namespace pod curl-arguments...
  local name=$1 ns=$2 p=$3; shift 3
  echo "$name $(kubectl -n "$ns" exec "$p" -- curl -s -o /dev/null -m 6 -w '%{http_code}' "$@")"
}
results=$(
  call secret orbit probe http://10.66.0.21:7070 &
  call secret2 orbit web http://10.66.0.21:7070 &
  call status orbit probe http://10.66.0.21:7071 &
  call neighbour orbit probe http://10.66.0.22:7070 &
  call internet orbit probe https://kubernetes.io &
  call same orbit probe http://web.orbit.svc.cluster.local &
  call kubesystem orbit probe http://kube-dns.kube-system.svc.cluster.local:9153/metrics &
  call other orbit probe "http://$(kubectl -n relay get pod web -o jsonpath='{.status.podIP}')" &
  call ingress relay web "http://$(kubectl -n orbit get pod web -o jsonpath='{.status.podIP}')" &
  call relay relay web http://10.66.0.21:7070 &
  wait
)
is() { grep -qx "$1 $2" <<<"$results"; }
t "blocked: metadata server on port 7070" is secret 000
t "blocked for every Pod in orbit, not only probe" is secret2 000
t "allowed: metadata server on port 7071" is status 200
t "allowed: another server on port 7070 (10.66.0.22)" is neighbour 200
t "allowed: the internet, including DNS" is internet 200
t "allowed: Pods in the same Namespace" is same 200
t "allowed: Pods in Namespace kube-system" is kubesystem 200
t "blocked: Pods in other Namespaces" is other 000
t "ingress to orbit still works" is ingress 200
t "Namespace relay is not affected" is relay 200
t "the Pods in orbit are the original ones" [ "$(kubectl -n orbit get pod -o json | jq -c '[.items[] | [.metadata.name, .metadata.labels, .spec.containers[0].image]]')" = '[["probe",{"app":"probe"},"nginx:1.28"],["web",{"app":"web"},"nginx:1.28"]]' ]
t "/opt/course/12/blocked.txt holds the curl error" grep -q 'curl: (28)' /opt/course/12/blocked.txt
finish
