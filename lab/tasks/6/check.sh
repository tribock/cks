source /opt/lab/tasks/lib.sh
exec 2>/dev/null  # failed lookups show up as FAIL lines
t "Namespace clearing has automatic sidecar injection" [ "$(kubectl get ns clearing -o jsonpath='{.metadata.labels.istio-injection}')" = enabled ]
# The sidecar is a normal container or, in newer Istio releases, a restartable init container.
for a in settlement teller; do
  p=$(running_pod clearing $a)
  t "$a: running Pod has a sidecar" grep -qw istio-proxy <<<"$(kubectl -n clearing get pod "$p" -o jsonpath='{.spec.containers[*].name} {.spec.initContainers[*].name}')"
done
pa=$(kubectl -n clearing get peerauthentications.security.istio.io clearing-strict -o json)
t "PeerAuthentication clearing-strict has mode STRICT" jq -e '.spec.mtls.mode == "STRICT"' <<<"$pa"
t "PeerAuthentication clearing-strict covers the whole Namespace" jq -e '.spec | has("selector") or has("portLevelMtls") | not' <<<"$pa"
dr=$(kubectl -n clearing get destinationrules.networking.istio.io clearing-mtls -o json)
t "DestinationRule clearing-mtls has TLS mode ISTIO_MUTUAL" jq -e '.spec.trafficPolicy.tls.mode == "ISTIO_MUTUAL"' <<<"$dr"
t "DestinationRule clearing-mtls covers all Services of the Namespace" jq -e '.spec.host == "*.clearing.svc.cluster.local"' <<<"$dr"
req() { kubectl -n "$1" exec "$(running_pod "$1" "$2")" -c main -- curl -s -m 5 -o /dev/null -w '%{http_code}' http://settlement.clearing.svc.cluster.local; }
t "teller still reaches settlement" [ "$(req clearing teller)" = 200 ]
o=$(req branch outsider)
t "outsider no longer reaches settlement" [ "$o" = 000 ]
t "/opt/course/6/refused.txt holds the curl error" grep -Eqi 'curl: \((56|52|35)\)' /opt/course/6/refused.txt
finish
