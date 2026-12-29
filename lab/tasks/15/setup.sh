source /opt/lab/tasks/lib.sh
gatekeeper_up
kubectl delete constrainttemplate k8sfixedtags --ignore-not-found >/dev/null  # removes its constraints too
kubectl delete ns depot depot-dev --ignore-not-found >/dev/null
course 15
kubectl create ns depot >/dev/null
kubectl create ns depot-dev >/dev/null
kubectl -n depot create deployment courier --image=busybox --replicas=2 -- sleep infinity >/dev/null
kubectl -n depot rollout status deploy/courier --timeout=180s || die "courier did not start"
cat > /opt/course/15/template.yaml <<'YAML'
apiVersion: templates.gatekeeper.sh/v1
kind: ConstraintTemplate
metadata:
  name: k8sfixedtags
spec:
  crd:
    spec:
      names:
        kind: K8sFixedTags
  targets:
  - target: admission.k8s.gatekeeper.sh
    rego: |
      package k8sfixedtags

      violation[{"msg": msg}] {
        c := input.review.object.spec.containers[0]
        floating(c.image)
        msg := sprintf("container %v: image %v has no fixed tag", [c.name, c.image])
      }

      floating(image) {
        endswith(image, ":latest")
      }
YAML
cat > /opt/course/15/constraint.yaml <<'YAML'
apiVersion: constraints.gatekeeper.sh/v1beta1
kind: K8sFixedTags
metadata:
  name: fixed-tags-depot
spec:
  enforcementAction: warn
  match:
    kinds:
    - apiGroups: ["apps"]
      kinds: ["Pod"]
    namespaces: ["depot"]
YAML
kubectl apply -f /opt/course/15/template.yaml >/dev/null || die "Could not create the ConstraintTemplate"
for _ in $(seq 30); do kubectl apply -f /opt/course/15/constraint.yaml >/dev/null 2>&1 && break; sleep 2; done
kubectl get k8sfixedtags fixed-tags-depot >/dev/null || die "Could not create the constraint"
echo "Task 15 is ready. Start with: ./lab.sh ssh cks-cp"
