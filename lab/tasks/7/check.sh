source /opt/lab/tasks/lib.sh
exec 2>/dev/null  # failed lookups show up as FAIL lines
ct=$(kubectl get constrainttemplate k8strustedimages -o json)
t "ConstraintTemplate k8strustedimages creates the kind K8sTrustedImages" jq -e '.spec.crd.spec.names.kind == "K8sTrustedImages"' <<<"$ct"
t "ConstraintTemplate compiled without errors" jq -e '.status.created == true and ([.status.byPod[]?.errors // [] | length] | add // 0) == 0' <<<"$ct"
c=$(kubectl get k8strustedimages trusted-images-lending -o json)
t "Constraint trusted-images-lending exists" [ -n "$c" ]
t "Constraint applies to Namespace lending only" jq -e '.spec.match.namespaces == ["lending"]' <<<"$c"
t "parameter prefixes lists the three prefixes" jq -e '(.spec.parameters.prefixes | sort) == ["docker.io/library/","quay.io/lending/","registry.k8s.io/"]' <<<"$c"
# Server-side dry runs go through admission but create nothing.
try() { # namespace image [init image]
  local init=''; [[ -n ${3:-} ]] && init="initContainers: [{name: i, image: \"$3\"}],"
  kubectl create --dry-run=server -f - 2>&1 <<<"{apiVersion: v1, kind: Pod, metadata: {name: probe, namespace: $1}, spec: {$init containers: [{name: ok, image: \"registry.k8s.io/pause:3.10\"}, {name: c, image: \"$2\"}]}}"
}
allowed() { grep -q 'created' <<<"$(try "$@")"; }  # no pipe: with pipefail a rejected Pod would count as an error
denied()  { grep -q 'denied the request.*trusted-images-lending' <<<"$(try "$@")"; }
for i in docker.io/library/nginx:1.28 quay.io/lending/api:1 registry.k8s.io/pause:3.10; do t "allowed: $i" allowed lending "$i"; done
t "denied: ghcr.io/evil/app:1, also as the second container" denied lending ghcr.io/evil/app:1
t "denied: evil.io/docker.io/library/nginx:1 (prefix in the middle)" denied lending evil.io/docker.io/library/nginx:1
t "denied: an untrusted image in an init container" denied lending docker.io/library/nginx:1.28 ghcr.io/evil/init:1
t "other Namespaces are not affected" allowed lending-test ghcr.io/evil/app:1
t "/opt/course/7/rejection.txt holds the rejection" grep -q 'denied the request.*trusted-images-lending' /opt/course/7/rejection.txt
finish
