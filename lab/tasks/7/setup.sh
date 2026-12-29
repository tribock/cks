source /opt/lab/tasks/lib.sh
gatekeeper_up
kubectl delete constrainttemplate k8strustedimages --ignore-not-found >/dev/null  # removes its constraints too
kubectl delete ns lending lending-test --ignore-not-found >/dev/null
course 7
kubectl create ns lending >/dev/null
kubectl create ns lending-test >/dev/null
echo "Task 7 is ready. Start with: ./lab.sh ssh cks-cp"
