source /opt/lab/tasks/lib.sh
kubectl -n default delete deploy frontdesk --ignore-not-found >/dev/null
kubectl label node cks-node1 hardening- >/dev/null
$N1 'f=$(sudo grep -rl "profile frontdesk-guard" /etc/apparmor.d); [ -n "$f" ] && sudo rm -f $f; echo -n frontdesk-guard | sudo tee /sys/kernel/security/apparmor/.remove' >/dev/null 2>&1
course 17
echo "Task 17 is ready. Start with: ./lab.sh ssh cks-cp"
