source /opt/lab/tasks/lib.sh
exec 2>/dev/null  # failed lookups show up as FAIL lines
l() { kubectl get ns scoring -o json | jq -r --arg k "pod-security.kubernetes.io/$1" '.metadata.labels[$k]'; }
t "Namespace enforces baseline" [ "$(l enforce)" = baseline ]
t "Namespace warns about restricted" [ "$(l warn)" = restricted ]
d=$(kubectl -n scoring get deploy risk-engine -o json)
t "risk-engine: 2 up-to-date replicas are available" jq -e '.spec.replicas == 2 and .status.updatedReplicas == 2 and .status.availableReplicas == 2 and .status.replicas == 2' <<<"$d"
t "risk-engine: image and command are unchanged" jq -e '.spec.template.spec.containers[0] | .image == "busybox:1.37" and .command[2] == "while true; do id; sleep 10; done"' <<<"$d"
t "risk-engine: runAsNonRoot is set" jq -e '.spec.template.spec | .securityContext.runAsNonRoot == true or .containers[0].securityContext.runAsNonRoot == true' <<<"$d"
t "risk-engine: process runs as UID 1000" [ "$(kubectl -n scoring exec "$(running_pod scoring risk-engine)" -- id -u)" = 1000 ]
t "risk-engine: allowPrivilegeEscalation is false" jq -e '.spec.template.spec.containers[0].securityContext.allowPrivilegeEscalation == false' <<<"$d"
p=$(kubectl -n scoring get pod risk-validator -o json)
t "risk-validator: Pod with image nginx:1.28 is ready" jq -e '.status.containerStatuses[0].ready and (.spec.containers[0] | .image == "nginx:1.28" and .command == null and .args == null)' <<<"$p"
t "risk-validator: runs as UID 1000" [ "$(kubectl -n scoring exec risk-validator -- id -u)" = 1000 ]
t "risk-validator: nginx answers on port 80" [ "$(kubectl -n scoring exec risk-validator -- curl -s -o /dev/null -w '%{http_code}' http://127.0.0.1)" = 200 ]
# Dry run of the stricter label: the API server lists every Pod that would violate it.
w=$(kubectl label --dry-run=server --overwrite ns scoring pod-security.kubernetes.io/enforce=restricted 2>&1)
for n in risk-engine risk-validator; do
  t "$n: meets the restricted standard" [ -n "$(kubectl -n scoring get pod -o name | grep "/$n")" -a -z "$(grep "$n" <<<"$w")" ]
done
t "/opt/course/8/denied.txt holds the rejection of debug" grep -q 'violates PodSecurity "baseline' /opt/course/8/denied.txt
finish
