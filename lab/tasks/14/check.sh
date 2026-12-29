source /opt/lab/tasks/lib.sh
exec 2>/dev/null  # failed lookups show up as FAIL lines
ct=$(kubectl get constrainttemplate k8sworkloadlabels -o json)
t "ConstraintTemplate k8sworkloadlabels creates the kind K8sWorkloadLabels" jq -e '.spec.crd.spec.names.kind == "K8sWorkloadLabels"' <<<"$ct"
t "ConstraintTemplate compiled without errors" jq -e '.status.created == true and ([.status.byPod[]?.errors // [] | length] | add // 0) == 0' <<<"$ct"
c=$(kubectl get k8sworkloadlabels payroll-labels -o json)
t "Constraint applies to Deployments in Namespace payroll only" jq -e '.spec.match | .namespaces == ["payroll"] and ([.kinds[].kinds[]] == ["Deployment"])' <<<"$c"
t "parameter labels lists team and cost-center" jq -e '(.spec.parameters.labels | sort) == ["cost-center","team"]' <<<"$c"
t "Constraint now rejects violations" jq -e '(.spec.enforcementAction // "deny") == "deny"' <<<"$c"
f=/opt/course/14/violations.txt
t "violations.txt lists exactly the Deployments that violated the policy" [ "$(sed 's/[[:space:]]*$//' $f | grep . | sort | paste -sd,)" = archive,bonus,expenses ]
d=$(kubectl -n payroll get deploy -o json)
t "all five Deployments have both labels with the right values" jq -e '[.items[] | select(.metadata.name | IN("wages","bonus","archive","pension","expenses")) | select(.metadata.labels.team == "people" and .metadata.labels["cost-center"] == "cc-100")] | length == 5' <<<"$d"
t "labels that were there before are still there" jq -e '[.items[] | {(.metadata.name): .metadata.labels}] | add | .pension.tier == "backend" and .expenses.owner == "people"' <<<"$d"
# Server-side dry runs go through admission but create nothing.
try() { # namespace labels
  kubectl create --dry-run=server -f - 2>&1 <<<"{apiVersion: apps/v1, kind: Deployment, metadata: {name: probe, namespace: $1, labels: $2}, spec: {selector: {matchLabels: {app: probe}}, template: {metadata: {labels: {app: probe, team: x, cost-center: x}}, spec: {containers: [{name: c, image: \"registry.k8s.io/pause:3.10\"}]}}}}"
}
t "allowed: a Deployment with both labels" grep -q created <<<"$(try payroll '{team: a, cost-center: b}')"
m=$(try payroll '{team: a}')
t "denied: cost-center is missing, and the message names it" grep -q 'payroll-labels.*cost-center' <<<"$m"
t "the message does not name labels that are present" [ -n "$(grep payroll-labels <<<"$m")" -a -z "$(sed 's/.*payroll-labels\]//' <<<"$m" | grep -w team)" ]
m=$(try payroll '{}')
t "denied: no labels at all, and the message names both" [ -n "$(grep -E 'payroll-labels.*cost-center' <<<"$m")" -a -n "$(grep -E 'payroll-labels.*team' <<<"$m")" ]
t "other Namespaces are not affected" grep -q created <<<"$(try payroll-test '{}')"
t "/opt/course/14/rejection.txt holds the rejection" grep -q 'denied the request.*payroll-labels' /opt/course/14/rejection.txt
finish
