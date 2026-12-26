source /opt/lab/tasks/lib.sh
exec 2>/dev/null  # failed lookups show up as FAIL lines
t "profile is loaded on cks-node1 in enforce mode" [ "$(profile_mode restrict-app-writes)" = enforce ]
t "profile file is below /etc/apparmor.d on cks-node1" $N1 'sudo grep -rq "profile restrict-app-writes" /etc/apparmor.d'
t "cks-node1 has label security=apparmor" [ "$(kubectl get node cks-node1 -o jsonpath='{.metadata.labels.security}')" = apparmor ]
t "Deployment uses nodeSelector security=apparmor" [ "$(kubectl -n gate get deploy gatekeeper -o jsonpath='{.spec.template.spec.nodeSelector.security}')" = apparmor ]
p=$(running_pod gate gatekeeper 2>/dev/null)
t "Pod is running on cks-node1" [ "$(kubectl -n gate get pod "$p" -o jsonpath='{.spec.nodeName}')" = cks-node1 ]
cur() { kubectl -n gate exec "$p" -c "$1" -- cat /proc/1/attr/current; }
t "container app is confined by the profile" [ "$(cur app)" = "restrict-app-writes (enforce)" ]
l=$(cur logger 2>/dev/null)
t "container logger is running without that profile" [ -n "$l" -a "$l" != "restrict-app-writes (enforce)" ]
t "/opt/course/1/profile-name is correct" [ "$(tr -d '[:space:]' < /opt/course/1/profile-name)" = restrict-app-writes ]
t "/opt/course/1/proof shows the denied write" grep -q 'Permission denied' /opt/course/1/proof
finish
