source /opt/lab/tasks/lib.sh
kubectl delete ns wires --ignore-not-found >/dev/null
for n in "" "$N1"; do $n sudo rm -f /var/lib/kubelet/seccomp/profiles/transfer-restrict.json; done
course 11
kubectl create ns wires >/dev/null
echo "Task 11 is ready. Start with: ./lab.sh ssh cks-cp"
