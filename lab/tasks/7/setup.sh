source /opt/lab/tasks/lib.sh
if ! kubectl -n gatekeeper-system rollout status deploy/gatekeeper-controller-manager --timeout=5s >/dev/null 2>&1; then
  echo "Installing Gatekeeper $GATEKEEPER_VERSION; this takes a minute"
  f=$(mktemp)
  curl -fsSL --retry 3 -o "$f" "https://raw.githubusercontent.com/open-policy-agent/gatekeeper/$GATEKEEPER_VERSION/deploy/gatekeeper.yaml" || die "Could not download Gatekeeper"
  # One replica is enough here and saves memory.
  sed -i 's/^  replicas: 3$/  replicas: 1/' "$f"
  kubectl apply --server-side -f "$f" >/dev/null || die "Could not install Gatekeeper"
  rm -f "$f"
  for d in gatekeeper-controller-manager gatekeeper-audit; do kubectl -n gatekeeper-system rollout status deploy/$d --timeout=240s || die "Gatekeeper did not start"; done
fi
kubectl delete constrainttemplate k8strustedimages --ignore-not-found >/dev/null  # removes its constraints too
kubectl delete ns lending lending-test --ignore-not-found >/dev/null
course 7
kubectl create ns lending >/dev/null
kubectl create ns lending-test >/dev/null
echo "Task 7 is ready. Start with: ./lab.sh ssh cks-cp"
