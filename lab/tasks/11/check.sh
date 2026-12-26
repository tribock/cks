source /opt/lab/tasks/lib.sh
exec 2>/dev/null  # failed lookups show up as FAIL lines
j=$($N1 'sudo cat /var/lib/kubelet/seccomp/profiles/transfer-restrict.json')
t "profile exists on cks-node1 and is valid JSON" jq -e 'type == "object"' <<<"$j"
t "profile allows system calls by default" jq -e '.defaultAction == "SCMP_ACT_ALLOW"' <<<"$j"
t "profile blocks exactly the listed system calls with an error" jq -e '([.syscalls[] | select(.action == "SCMP_ACT_ERRNO") | .names[]] | unique) == (["unshare","ptrace","mount","umount2","pivot_root","chmod","fchmod","fchmodat"] | sort)' <<<"$j"
p=$(kubectl -n wires get pod transfer-agent -o json)
t "Pod transfer-agent with image nginx:1.28 is ready on cks-node1" jq -e '.spec.nodeName == "cks-node1" and .spec.containers[0].image == "nginx:1.28" and .status.containerStatuses[0].ready' <<<"$p"
t "Pod uses the Localhost profile" jq -e '[.spec.securityContext.seccompProfile, .spec.containers[0].securityContext.seccompProfile] | map(select(. != null)) | length > 0 and all(.type == "Localhost" and .localhostProfile == "profiles/transfer-restrict.json")' <<<"$p"
ex() { kubectl -n wires exec transfer-agent -- "$@" 2>&1; }
t "a seccomp filter is active in the container" grep -Eq '^Seccomp:[[:space:]]*2' <<<"$(ex cat /proc/1/status)"
t "chmod is blocked in the container" grep -q 'Operation not permitted' <<<"$(ex chmod 600 /etc/hostname /etc/nginx/nginx.conf)"
t "/opt/course/11/blocked.txt shows the blocked chmod" grep -q 'nginx.conf.*Operation not permitted' /opt/course/11/blocked.txt
finish
