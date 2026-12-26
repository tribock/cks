source /opt/lab/tasks/lib.sh
exec 2>/dev/null  # failed lookups show up as FAIL lines
re() { echo "Warning Credential file read \(time=[0-9:.]+ user=root container_id=[0-9a-f]{12} container_name=scanner file=$1 command=$2\)"; }
t "falco is running" $N1 'systemctl is-active --quiet falco-modern-bpf'
t "falco_rules.yaml is unchanged" $N1 'test -z "$(sudo dpkg -V falco | grep "/falco_rules.yaml")"'
t "the rule is in falco_rules.local.yaml" $N1 'sudo grep -Eq "rule: *Credential File Read" /etc/falco/falco_rules.local.yaml'
# Trigger it again with other commands than the task asks for, plus one read that must stay silent.
p=$(running_pod fraud fraud-scan)
ex() { kubectl -n fraud exec "$p" -- "$@" >/dev/null; }
ex head -c 3 /etc/shadow; ex tail -c 3 /etc/bank/api.key; ex head -c 3 /etc/hostname
sleep 4
log=$(falco_log)
t "reading /etc/shadow raises the alert in the right format" grep -Eq "$(re /etc/shadow 'head -c 3 /etc/shadow')" <<<"$log"
t "reading a file below /etc/bank raises the alert too" grep -Eq "$(re /etc/bank/api.key 'tail -c 3 /etc/bank/api.key')" <<<"$log"
t "reading other files raises no alert" [ -z "$(grep 'Credential file read' <<<"$log" | grep 'file=/etc/hostname')" ]
f=/opt/course/9/alert.txt
t "alert.txt holds exactly one line" [ "$(grep -c . $f)" = 1 ]
t "alert.txt is the alert for cat /etc/shadow" grep -Eq "$(re /etc/shadow 'cat /etc/shadow')" $f
finish
