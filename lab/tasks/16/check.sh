source /opt/lab/tasks/lib.sh
exec 2>/dev/null  # failed lookups show up as FAIL lines
v=$(sudo ufw status verbose)
added=$(sudo ufw show added | grep '^ufw ' | sed "s/ comment '.*//")
t "ufw is active" grep -q '^Status: active' <<<"$v"
t "default policy: deny incoming, allow outgoing" grep -q '^Default: deny (incoming), allow (outgoing)' <<<"$v"
t "only SSH and the two cluster ports are allowed" [ -n "$added" -a -z "$(grep -E '^ufw (allow|limit)' <<<"$added" | grep -vE '\b(22|6443|10250)\b|OpenSSH|ssh')" ]
for p in 6443 10250; do
  r=$(grep -E "^ufw (allow|limit) .*\b$p\b" <<<"$added")
  t "port $p is allowed only from 10.0.0.0/8" [ -n "$r" -a -z "$(grep -v 'from 10.0.0.0/8 ' <<<"$r")" ]
done
# A network namespace plays a computer outside 10.0.0.0/8.
cleanup() { sudo ip netns del outside; sudo ip link del out-host; }
cleanup; trap cleanup EXIT
sudo ip netns add outside
sudo ip link add out-host type veth peer name out-ns netns outside
sudo ip addr add 172.31.99.1/24 dev out-host
sudo ip link set out-host up
sudo ip -n outside addr add 172.31.99.2/24 dev out-ns
sudo ip -n outside link set out-ns up
sleep 1
probe() { echo "timeout 3 bash -c '</dev/tcp/$1/$2'"; }
# Blocked calls need the full timeout, so all run at the same time.
results=$(
  for p in 22 6443 10250 8088 9100; do
    { eval "sudo ip netns exec outside $(probe 172.31.99.1 $p)" && echo "out $p open" || echo "out $p blocked"; } &
    { $N1 "$(probe 10.77.0.10 $p)" && echo "in $p open" || echo "in $p blocked"; } &
  done
  wait
)
is() { grep -qx "$1" <<<"$results"; }
t "from outside: SSH works" is "out 22 open"
t "from outside: port 6443 is blocked" is "out 6443 blocked"
t "from outside: port 10250 is blocked" is "out 10250 blocked"
t "from outside: ports 8088 and 9100 are blocked" eval 'is "out 8088 blocked" && is "out 9100 blocked"'
t "from cks-node1: SSH works" is "in 22 open"
t "from cks-node1: port 6443 works" is "in 6443 open"
t "from cks-node1: port 10250 works" is "in 10250 open"
t "from cks-node1: ports 8088 and 9100 are blocked" eval 'is "in 8088 blocked" && is "in 9100 blocked"'
t "both nodes are Ready" [ "$(kubectl get nodes --no-headers | awk '$2 ~ /^Ready/' | wc -l)" = 2 ]
f=/opt/metro/reports/ufw-status.txt
now=$(sudo ufw status | grep -E 'ALLOW|LIMIT|DENY|REJECT' | tr -s ' ' | sed 's| $||')
t "$f shows the active firewall" grep -q '^Status: active' $f
t "$f has all current rules" [ -n "$now" -a -z "$(grep -vxFf <(sed 's/^\[ *[0-9]*\] *//; s/ IN / /' $f | tr -s ' ' | sed 's| $||') <<<"$now")" ]
finish
