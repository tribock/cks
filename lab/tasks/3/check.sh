source /opt/lab/tasks/lib.sh
exec 2>/dev/null  # failed lookups show up as FAIL lines
re='Critical Memory device opened \(container=[0-9a-f]{12} pod=hermes-[^ ]+ ns=fleet proc=head -c 1 /dev/mem\)'
log=$(falco_log)
t "falco is running" $N1 'systemctl is-active --quiet falco-modern-bpf'
t "falco_rules.yaml is unchanged" $N1 'test -z "$(sudo dpkg -V falco | grep "/falco_rules.yaml")"'
t "the rule is in falco_rules.local.yaml" $N1 'sudo grep -Eq "rule: *Memory Device Opened" /etc/falco/falco_rules.local.yaml'
t "falco logged the alert with the right priority and format" grep -Eq "$re" <<<"$log"
t "the rule never fired for the other Deployments" [ "$(grep 'Memory device opened' <<<"$log" | grep -Ec 'pod=(apollo|zephyr)-')" = 0 ]
t "/opt/course/3/alert.log holds an alert" grep -Eq "$re" /opt/course/3/alert.log
t "/opt/course/3/container-id matches the alert" grep -q "container=$(head -c 12 /opt/course/3/container-id 2>/dev/null || echo none) " <<<"$log"
r() { kubectl -n fleet get deploy "$1" -o jsonpath='{.spec.replicas}'; }
t "the offending Deployment is scaled to 0" [ "$(r hermes)" = 0 ]
t "the other Deployments still have 1 replica" [ "$(r apollo)$(r zephyr)" = 11 ]
finish
