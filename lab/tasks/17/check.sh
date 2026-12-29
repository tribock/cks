source /opt/lab/tasks/lib.sh
exec 2>/dev/null  # failed lookups show up as FAIL lines
t "profile frontdesk-guard is loaded on cks-node1 in enforce mode" [ "$(profile_mode frontdesk-guard)" = enforce ]
t "profile file is below /etc/apparmor.d on cks-node1" $N1 'sudo grep -rq "profile frontdesk-guard" /etc/apparmor.d'
t "cks-node1 has label hardening=apparmor" [ "$(kubectl get node cks-node1 -o jsonpath='{.metadata.labels.hardening}')" = apparmor ]
d=$(kubectl -n default get deploy frontdesk -o json)
t "frontdesk: 1 replica, one container web with image nginx:1.28" jq -e '.spec.replicas == 1 and ([.spec.template.spec.containers[] | [.name, .image]] == [["web","nginx:1.28"]])' <<<"$d"
t "frontdesk: nodeSelector hardening=apparmor" jq -e '.spec.template.spec.nodeSelector.hardening == "apparmor"' <<<"$d"
t "frontdesk: container web uses the profile" jq -e '.spec.template.spec.containers[0].securityContext.appArmorProfile == {type: "Localhost", localhostProfile: "frontdesk-guard"}' <<<"$d"
t "frontdesk: the profile is not set for the whole Pod" jq -e '.spec.template.spec | has("containers") and .securityContext.appArmorProfile == null' <<<"$d"
# A second Pod with the profile, because frontdesk itself may not run.
# It ends by itself after a minute: with a profile that lacks "signal," nobody can stop it from outside.
ns=frontdesk-probe-$$
kubectl create ns $ns >/dev/null
# The kernel drops log messages when there are many, for example from the Pods of task 2. Lift the limit for the test.
since=$($N1 'date "+%F %T"')
limit=$($N1 'cat /proc/sys/kernel/printk_ratelimit')
trap 'kubectl delete ns $ns --wait=false >/dev/null; $N1 "sudo sysctl -qw kernel.printk_ratelimit=${limit:-5}"' EXIT
$N1 'sudo sysctl -qw kernel.printk_ratelimit=0'
kubectl apply -f - >/dev/null <<YAML
apiVersion: v1
kind: Pod
metadata: {name: probe, namespace: $ns}
spec:
  terminationGracePeriodSeconds: 1
  restartPolicy: Never
  nodeSelector: {kubernetes.io/hostname: cks-node1}
  containers:
  - name: probe
    image: nginx:1.28
    command: ["sleep", "60"]
    securityContext:
      appArmorProfile: {type: Localhost, localhostProfile: frontdesk-guard}
YAML
kubectl -n $ns wait --for=condition=Ready pod/probe --timeout=25s >/dev/null
ex() { timeout 15 kubectl -n $ns exec probe -- bash -c "$1" 2>&1; }
refused() { grep -q 'Permission denied' <<<"$(ex "$1")"; }
t "a container with the profile starts" [ "$(ex 'cat /proc/1/attr/current')" = "frontdesk-guard (enforce)" ]
t "denied: writing to a file directly in /var/cache" refused 'echo x > /var/cache/probe17'
t "denied: writing in a subdirectory, /var/cache/nginx" refused 'echo x > /var/cache/nginx/probe17'
t "denied: writing below /etc/nginx" refused 'echo x > /etc/nginx/conf.d/probe17'
t "denied: reading /etc/shadow" refused 'cat /etc/shadow'
t "allowed: reading files in the protected directories" [ "$(ex 'cat /etc/nginx/nginx.conf >/dev/null && ls /var/cache/nginx >/dev/null && echo fine')" = fine ]
t "allowed: writing elsewhere, running programs, network" [ "$(ex 'echo x > /tmp/a && echo x > /etc/b && echo x > /var/c && curl -sk -m 5 -o /dev/null https://10.96.0.1/healthz && echo fine')" = fine ]
sleep 1
k=$($N1 "sudo journalctl -k -o cat --no-pager --since '$since'" | grep 'apparmor="DENIED"' | grep 'profile="frontdesk-guard"')
t "denied writes are recorded in the kernel log" eval 'grep -q "name=\"/var/cache/nginx/probe17\"" <<<"$k" && grep -q "name=\"/etc/nginx/conf.d/probe17\"" <<<"$k"'
t "denied reads of /etc/shadow are recorded in the kernel log" grep -q 'name="/etc/shadow"' <<<"$k"
t "/opt/course/17/logs shows why nginx does not start" grep -Eq '(/etc/nginx|/var/cache/nginx).*Permission denied' /opt/course/17/logs
finish
