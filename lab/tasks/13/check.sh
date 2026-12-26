source /opt/lab/tasks/lib.sh
exec 2>/dev/null  # failed lookups show up as FAIL lines
# Falco prints the target as a PID or, if it knows the process, as its name.
f=/opt/course/13/logs
cid() { kubectl -n vigil get pod -l app=$1 -o jsonpath='{.items[0].status.containerStatuses[0].containerID}' | sed 's|.*//||' | head -c 12; }
ssh_re="Warning host_ssh_access file=/etc/ssh/ssh_host_ed25519_key.pub container=$(cid inventory)( |$)"
kill_re="Informational signal_sent signal=SIGTERM target=[^ ]+ process=sh container=$(cid supervisor)( |$)"
# Only alerts of the current rules count, not those of earlier attempts.
sleep 6
log=$($N1 'a=$(date -d "$(systemctl show -P ActiveEnterTimestamp falco-modern-bpf)" +%s); b=$(stat -c %Y /etc/falco/falco_rules.local.yaml)
  sudo journalctl -u falco-modern-bpf -o cat --no-pager --since "@$(( (a > b ? a : b) + 2 ))"')
rules=$($N1 'sudo cat /etc/falco/falco_rules.local.yaml')
t "falco is running" $N1 'systemctl is-active --quiet falco-modern-bpf'
t "falco_rules.yaml is unchanged" $N1 'test -z "$(sudo dpkg -V falco | grep "/falco_rules.yaml")"'
t "both rules are in falco_rules.local.yaml" [ "$(grep -Ec '^- *rule: *"?(Host SSH Access|Signal Sent)"? *$' <<<"$rules")" = 2 ]
t "no new macros or lists" [ -n "$rules" -a -z "$(grep -E '^- *(macro|list):' <<<"$rules")" ]
t "rule 'Host SSH Access' fires with the right priority and format" grep -Eq "$ssh_re" <<<"$log"
t "rule 'Host SSH Access' reports only files below /etc/ssh" [ -z "$(grep ' host_ssh_access ' <<<"$log" | grep -v ' file=/etc/ssh')" ]
t "rule 'Signal Sent' fires with the right priority and format" grep -Eq "$kill_re" <<<"$log"
t "rule 'Signal Sent' also reports processes on the host" grep -Eq "Informational signal_sent signal=[^ ]+ target=.+ process=.+ container=host( |$)" <<<"$log"
t "$f has alerts from rule 'Host SSH Access'" grep -Eq "$ssh_re" $f
t "$f has alerts from rule 'Signal Sent'" grep -Eq "$kill_re" $f
span=$(grep -Eo '[0-9]{2}:[0-9]{2}:[0-9]{2}\.[0-9]+: (Warning host_ssh_access|Informational signal_sent)' $f | awk -F'[:.]' '{s=$1*3600+$2*60+$3; if(NR==1)b=s; e=s} END{print (e-b+86400)%86400}')
t "$f covers about 30 seconds or more" [ "${span:-0}" -ge 24 ]
finish
