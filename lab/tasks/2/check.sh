source /opt/lab/tasks/lib.sh
exec 2>/dev/null  # failed lookups show up as FAIL lines
t "profile ledger-guard is loaded in enforce mode" [ "$(profile_mode ledger-guard)" = enforce ]
t "profile file will also load in enforce mode after a reboot" $N1 'sudo grep -q "profile ledger-guard" /etc/apparmor.d/ledger-guard && ! sudo grep -q complain /etc/apparmor.d/ledger-guard && ! test -e /etc/apparmor.d/force-complain/ledger-guard'
declare -A before
lines() { kubectl -n vault exec "$(running_pod vault "$1")" -- wc -l /data/ledger.log; }
for d in ledger ledger-api; do before[$d]=$(lines $d); done
sleep 7  # the app loop runs every 3 to 4 seconds
for d in ledger ledger-api; do
  p=$(running_pod vault $d 2>/dev/null)
  ex() { kubectl -n vault exec "$p" -- "$@"; }
  t "$d: running and confined by ledger-guard (enforce)" [ "$(ex cat /proc/1/attr/current)" = "ledger-guard (enforce)" ]
  t "$d: still writes to /data/ledger.log" [ -n "${before[$d]}" -a "${before[$d]}" != "$(lines $d)" ]
  w=$(ex bash -c 'echo x > /etc/probe' 2>&1); t "$d: cannot write below /etc" grep -q 'Permission denied' <<<"$w"
  c=$(ex bash -c '/usr/bin/curl --version' 2>&1); t "$d: cannot execute /usr/bin/curl" grep -q 'Permission denied' <<<"$c"
done
k=$($N1 'sudo journalctl -k -o cat --no-pager --since "$(cat /opt/lab/start2)"' | grep 'apparmor="DENIED"' | grep 'profile="ledger-guard"')
t "denied writes show up in the kernel log" grep -q 'name="/etc/ledger-backdoor"' <<<"$k"
t "denied curl executions show up in the kernel log" grep -q 'name="/usr/bin/curl"' <<<"$k"
t "/opt/course/2/denied.log holds a denied write to /etc/ledger-backdoor" grep -q 'apparmor="DENIED".*name="/etc/ledger-backdoor"' /opt/course/2/denied.log
finish
