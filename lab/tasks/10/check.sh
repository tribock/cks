source /opt/lab/tasks/lib.sh
exec 2>/dev/null  # failed lookups show up as FAIL lines
p=$(kubectl -n identity get pod doc-portal -o json)
t "Pod is running and both containers are ready" jq -e '[.status.containerStatuses[] | select(.ready)] | length == 2' <<<"$p"
t "images and the heartbeat command are unchanged" jq -e '[.spec.containers[].image] == ["nginx:1.28","busybox:1.37"] and .spec.containers[1].command[2] == "while true; do date > /tmp/heartbeat; sleep 5; done"' <<<"$p"
t "Pod level: runAsNonRoot is true and runAsUser is 101" jq -e '.spec.securityContext | .runAsNonRoot == true and .runAsUser == 101' <<<"$p"
for c in web heartbeat; do
  t "$c: process runs as UID 101" [ "$(kubectl -n identity exec doc-portal -c $c -- id -u)" = 101 ]
  t "$c: root filesystem is read-only" jq -e --arg c $c '.spec.containers[] | select(.name == $c) | .securityContext.readOnlyRootFilesystem == true' <<<"$p"
  t "$c: privilege escalation is disabled" jq -e --arg c $c '.spec.containers[] | select(.name == $c) | .securityContext.allowPrivilegeEscalation == false' <<<"$p"
done
t "only emptyDir volumes were added" jq -e '[.spec.volumes[] | select(.name | startswith("kube-api-access") | not)] | length > 0 and all(has("emptyDir"))' <<<"$p"
m() { jq -c --arg c "$1" '[.spec.containers[] | select(.name == $c) | .volumeMounts[] | select(.mountPath | startswith("/var/run/secrets/") | not) | .mountPath | rtrimstr("/") | sub("^/run$"; "/var/run")] | sort' <<<"$p"; }
t "web: writable only at /tmp, /var/cache/nginx and /var/run" [ "$(m web)" = '["/tmp","/var/cache/nginx","/var/run"]' ]
t "heartbeat: writable only at /tmp" [ "$(m heartbeat)" = '["/tmp"]' ]
t "heartbeat still writes its file" kubectl -n identity exec doc-portal -c heartbeat -- test -s /tmp/heartbeat
t "nginx still answers" [ "$(kubectl -n identity exec doc-portal -c web -- curl -s -o /dev/null -w '%{http_code}' http://127.0.0.1)" = 200 ]
t "/opt/course/10/proof.txt shows the refused write" grep -q '/var/tmp/test.*Read-only file system' /opt/course/10/proof.txt
finish
