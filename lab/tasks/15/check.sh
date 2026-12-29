source /opt/lab/tasks/lib.sh
exec 2>/dev/null  # failed lookups show up as FAIL lines
ct=$(kubectl get constrainttemplate k8sfixedtags -o json)
t "ConstraintTemplate k8sfixedtags compiled without errors" jq -e '.status.created == true and ([.status.byPod[]?.errors // [] | length] | add // 0) == 0' <<<"$ct"
c=$(kubectl get k8sfixedtags fixed-tags-depot -o json)
t "Constraint fixed-tags-depot still covers Namespace depot only" jq -e '.spec.match.namespaces == ["depot"]' <<<"$c"
# Server-side dry runs go through admission but create nothing.
try() { # namespace image [init image]
  local init=''; [[ -n ${3:-} ]] && init="initContainers: [{name: i, image: \"$3\"}],"
  kubectl create --dry-run=server -f - 2>&1 <<<"{apiVersion: v1, kind: Pod, metadata: {name: probe, namespace: $1}, spec: {$init containers: [{name: ok, image: \"busybox:1.37\"}, {name: c, image: \"$2\"}]}}"
}
allowed() { grep -q 'created' <<<"$(try "$@")"; }
denied()  { grep -q 'denied the request.*fixed-tags-depot' <<<"$(try "$@")"; }
t "allowed: busybox:1.37" allowed depot busybox:1.37
t "allowed: an image with a digest instead of a tag" allowed depot "busybox@sha256:$(printf 'a%.0s' {1..64})"
t "denied: busybox:latest, also as the second container" denied depot busybox:latest
t "denied: an image without a tag" denied depot busybox
t "denied: an init container with the tag latest" denied depot busybox:1.37 busybox:latest
t "denied: an init container without a tag" denied depot busybox:1.37 busybox
t "Namespace depot-dev is not affected" allowed depot-dev busybox:latest
d=$(kubectl -n depot get deploy courier -o json)
t "courier uses busybox:1.37" jq -e '[.spec.template.spec.containers[].image] == ["busybox:1.37"]' <<<"$d"
t "courier: 2 up-to-date replicas are available" jq -e '.spec.replicas == 2 and .status.updatedReplicas == 2 and .status.availableReplicas == 2 and .status.replicas == 2' <<<"$d"
t "/opt/course/15/rejection.txt holds the rejection" grep -q 'denied the request.*fixed-tags-depot' /opt/course/15/rejection.txt
finish
