source /opt/lab/tasks/lib.sh
gatekeeper_up
kubectl delete constrainttemplate k8sworkloadlabels --ignore-not-found >/dev/null  # removes its constraints too
kubectl delete ns payroll payroll-test --ignore-not-found >/dev/null
course 14
kubectl create ns payroll >/dev/null
kubectl create ns payroll-test >/dev/null
# Each entry: name|labels of the Deployment
for x in 'wages|{team: people, cost-center: cc-100}' 'bonus|{team: people}' 'archive|{}' 'pension|{team: people, cost-center: cc-100, tier: backend}' 'expenses|{cost-center: cc-100, owner: people}'; do
n=${x%%|*}
kubectl apply -f - >/dev/null <<YAML
apiVersion: apps/v1
kind: Deployment
metadata: {name: $n, namespace: payroll, labels: ${x#*|}}
spec:
  replicas: 1
  selector:
    matchLabels: {app: $n}
  template:
    metadata:
      labels: {app: $n}
    spec:
      containers:
      - name: main
        image: registry.k8s.io/pause:3.10
YAML
done
for n in wages bonus archive pension expenses; do kubectl -n payroll rollout status deploy/$n --timeout=180s || die "$n did not start"; done
echo "Task 14 is ready. Start with: ./lab.sh ssh cks-cp"
