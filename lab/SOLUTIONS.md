# Solutions

Try each task first. All commands start on `cks-cp`.

## Task 1

```bash
scp /opt/course/1/app-profile cks-node1:
ssh cks-node1
sudo cp app-profile /etc/apparmor.d/
sudo apparmor_parser -r /etc/apparmor.d/app-profile   # -r also works when it is not loaded yet
sudo aa-status | grep restrict
exit

grep ^profile /opt/course/1/app-profile
echo restrict-app-writes > /opt/course/1/profile-name
k label node cks-node1 security=apparmor
vim /opt/course/1/deployment.yaml
```

```yaml
    spec:
      nodeSelector:
        security: apparmor
      containers:
      - name: app
        image: busybox:1.37
        securityContext:            # container level, so logger is not affected
          appArmorProfile:
            type: Localhost
            localhostProfile: restrict-app-writes
```

```bash
k apply -f /opt/course/1/deployment.yaml
k -n gate exec deploy/gatekeeper -c app -- touch /tmp/test 2> /opt/course/1/proof
k -n gate exec deploy/gatekeeper -c app -- cat /proc/1/attr/current   # proves the confinement
```

**Remember**
- `localhostProfile` is the name after the word `profile` in the file, not the file name.
- The profile must be loaded on every node where the Pod can run. That is why the task has a node label.
- A file in `/etc/apparmor.d` is loaded at boot. `apparmor_parser` loads it now. You need both.

## Task 2

```bash
k -n vault describe pod -l app=ledger-api   # "apparmor profile not found ledger-gaurd"
k -n vault edit deploy ledger-api           # ledger-gaurd -> ledger-guard

ssh cks-node1
sudo vim /etc/apparmor.d/ledger-guard
```

```
#include <tunables/global>

profile ledger-guard flags=(attach_disconnected,mediate_deleted) {
  #include <abstractions/base>

  file,
  network,
  capability,
  signal,

  audit deny /etc/** wl,
  audit deny /usr/bin/curl x,
}
```

```bash
sudo apparmor_parser -r /etc/apparmor.d/ledger-guard
sudo aa-status
exit
ssh cks-node1 'sudo dmesg | grep DENIED | grep ledger-backdoor | tail -1' > /opt/course/2/denied.log
```

**Remember**
- `complain` in the flags means that violations are only logged. Remove it by hand or run `sudo aa-enforce /etc/apparmor.d/ledger-guard`.
- A plain `deny` rule blocks without logging. Use `audit deny` when you need the log line.
- `deny` always wins over allow rules, whatever their order.
- `/etc/*` matches only files directly in `/etc`. `/etc/**` includes subdirectories.
- Reloading with `-r` also changes running processes, so Pods that already use the profile need no restart.

## Task 3

```bash
ssh cks-node1
sudo vim /etc/falco/falco_rules.local.yaml
```

```yaml
- rule: Memory Device Opened
  desc: A process in a container opened /dev/mem
  condition: open_read and container and fd.name = /dev/mem
  output: Memory device opened (container=%container.id pod=%k8s.pod.name ns=%k8s.ns.name proc=%proc.cmdline)
  priority: CRITICAL
```

```bash
sudo falco -V /etc/falco/falco_rules.yaml -V /etc/falco/falco_rules.local.yaml   # check the syntax first
sudo systemctl restart falco
sudo journalctl -u falco-modern-bpf -f | grep "Memory device"
exit

ssh cks-node1 'sudo journalctl -u falco-modern-bpf -o cat | grep "Memory device" | tail -1' > /opt/course/3/alert.log
grep -oP 'container=\K\w+' /opt/course/3/alert.log > /opt/course/3/container-id
k -n fleet scale deploy hermes --replicas 0
```

**Remember**
- `open_read`, `open_write`, `spawned_process` and `container` are macros in `falco_rules.yaml`. Search there first: `grep -A3 "macro: open_read" /etc/falco/falco_rules.yaml`.
- `sudo falco --list | grep k8s` shows the available fields.
- `journalctl -u falco` shows nothing here because the real unit is `falco-modern-bpf`. `systemctl list-units 'falco*'` gives you the name.
- If a field is missing, `sudo crictl ps | grep <container id>` and `sudo crictl pods` lead you from the container ID to the Pod.

## Task 4

```bash
ssh cks-node1
sudo falco -V /etc/falco/falco_rules.yaml -V /etc/falco/rules.d/platform.yaml   # names the error
sudo vim /etc/falco/rules.d/platform.yaml
#   spawned_processes -> spawned_process
#   WARN              -> WARNING
sudo vim /etc/falco/falco_rules.local.yaml
```

```yaml
- rule: Read sensitive file untrusted
  output: "%evt.time,%container.id,%container.name,%user.name,%k8s.ns.name,%k8s.pod.name"
  priority: ERROR
  override:
    output: replace
    priority: replace
```

```bash
sudo systemctl restart falco
systemctl is-active falco-modern-bpf
exit

ssh cks-node1 'sudo timeout 35 journalctl -u falco-modern-bpf -f -n 0 -o cat' > /opt/course/4/falco.log
```

**Remember**
- Falco reports only one error at a time here, first the priority and then the unknown macro. Validate again after every fix.
- Files load in the order of `rules_files` in `/etc/falco/falco.yaml`: the default rules, then the local file, then `rules.d`. Later definitions win.
- With `override` you state only the fields you change. Without it, you must copy the complete rule.
- Pass the default rules first when you validate with `-V`. Otherwise the macros in your file are unknown.
- Quote an output that starts with `%`, because YAML does not allow a plain value to start with that character.

## Task 5

```bash
cd /opt/course/5
mkdir keys && cd keys
COSIGN_PASSWORD=harbor-2027 cosign generate-key-pair      # writes cosign.key and cosign.pub here
cd ..

COSIGN_PASSWORD=harbor-2027 cosign sign-blob --yes --use-signing-config=false --tlog-upload=false \
  --key keys/cosign.key --bundle billing.bundle billing.yaml
cosign verify-blob --insecure-ignore-tlog=true --key keys/cosign.pub \
  --bundle billing.bundle billing.yaml > verify.txt 2>&1
cat verify.txt      # must contain "Verified OK"

for m in crane dock tide; do
  echo "== $m"
  cosign verify-blob --insecure-ignore-tlog=true --key vendor/vendor.pub --bundle vendor/$m.bundle vendor/$m.yaml
done
echo dock.yaml > tampered
```

**Remember**
- Cosign prints `Verified OK` to stderr. A plain `>` creates an empty file, so use `> file 2>&1`.
- Look at every answer file with `cat` before you move on.
- Sign with the private key, verify with the public key. The file itself is always the last argument.
- `sign-blob` and `verify-blob` are for files. `sign` and `verify` are for images in a registry.
- If a task does not mention the transparency log, you may not need these flags. `cosign sign-blob --help` lists them.

## Task 6

```bash
k label ns clearing istio-injection=enabled
k -n clearing rollout restart deploy      # existing Pods get no sidecar until they are recreated
k -n clearing get pods                    # READY 2/2
```

```yaml
apiVersion: security.istio.io/v1
kind: PeerAuthentication
metadata:
  name: clearing-strict
  namespace: clearing
spec:
  mtls:
    mode: STRICT
---
apiVersion: networking.istio.io/v1
kind: DestinationRule
metadata:
  name: clearing-mtls
  namespace: clearing
spec:
  host: "*.clearing.svc.cluster.local"
  trafficPolicy:
    tls:
      mode: ISTIO_MUTUAL
```

```bash
k -n branch exec deploy/outsider -- curl -sS http://settlement.clearing.svc.cluster.local 2> /opt/course/6/refused.txt
k -n clearing exec deploy/teller -- curl -sI http://settlement.clearing.svc.cluster.local
```

**Remember**
- PeerAuthentication is the server side: what a workload accepts. DestinationRule is the client side: what a workload sends.
- They belong to different API groups: `security.istio.io` and `networking.istio.io`. `k explain destinationrule.spec.trafficPolicy.tls` shows the fields.
- `ISTIO_MUTUAL` uses Istio's own certificates. `MUTUAL` needs certificate files that you supply.
- A host that starts with `*` must be quoted in YAML, because `*` starts an alias.
- In the Istio docs, search for "PeerAuthentication" and "DestinationRule". Both reference pages start with an example to copy.

## Task 7

```yaml
apiVersion: templates.gatekeeper.sh/v1
kind: ConstraintTemplate
metadata:
  name: k8strustedimages
spec:
  crd:
    spec:
      names:
        kind: K8sTrustedImages
      validation:
        openAPIV3Schema:
          type: object
          properties:
            prefixes:
              type: array
              items:
                type: string
  targets:
  - target: admission.k8s.gatekeeper.sh
    rego: |
      package k8strustedimages

      violation[{"msg": msg}] {
        c := all_containers[_]
        not trusted(c.image)
        msg := sprintf("container <%v> uses untrusted image <%v>", [c.name, c.image])
      }

      trusted(image) {
        startswith(image, input.parameters.prefixes[_])
      }

      all_containers[c] { c := input.review.object.spec.containers[_] }
      all_containers[c] { c := input.review.object.spec.initContainers[_] }
```

```bash
k get crd | grep k8strusted      # wait for it before you create the constraint
```

```yaml
apiVersion: constraints.gatekeeper.sh/v1beta1
kind: K8sTrustedImages
metadata:
  name: trusted-images-lending
spec:
  match:
    kinds:
    - apiGroups: [""]
      kinds: ["Pod"]
    namespaces: ["lending"]
  parameters:
    prefixes:
    - docker.io/library/
    - quay.io/lending/
    - registry.k8s.io/
```

```bash
k -n lending run intruder --image=ghcr.io/evil/app:1 2> /opt/course/7/rejection.txt
cat /opt/course/7/rejection.txt
```

**Remember**
- The template holds the logic and creates a new kind. The constraint is an object of that kind and holds the scope and the parameters.
- The template name must be the kind in lower case.
- `violation` lists what is wrong. Several rules with the same name mean "or".
- `not trusted(c.image)` is true when no prefix matches. `not startswith(c.image, input.parameters.prefixes[_])` does not work, because Rego rejects the unbound `_` there.
- If the template does not work, read `k get constrainttemplate k8strustedimages -o yaml`; Rego errors are in its status.
- A new constraint needs a few seconds before it rejects anything. If the test Pod is created, delete it and try again.

## Task 8

```bash
k label ns scoring pod-security.kubernetes.io/enforce=baseline pod-security.kubernetes.io/warn=restricted
k -n scoring edit deploy risk-engine
```

```yaml
    spec:                              # hostPID: true is removed
      securityContext:
        runAsNonRoot: true
        runAsUser: 1000
        seccompProfile:
          type: RuntimeDefault
      containers:
      - name: engine
        securityContext:
          allowPrivilegeEscalation: false
          capabilities:
            drop: ["ALL"]
```

```yaml
apiVersion: v1
kind: Pod
metadata:
  name: risk-validator
  namespace: scoring
spec:
  securityContext:
    runAsNonRoot: true
    runAsUser: 1000
    seccompProfile:
      type: RuntimeDefault
  containers:
  - name: risk-validator
    image: nginx:1.28
    securityContext:
      allowPrivilegeEscalation: false
      capabilities:
        drop: ["ALL"]
    volumeMounts:
    - {name: cache, mountPath: /var/cache/nginx}
    - {name: run, mountPath: /var/run}
  volumes:
  - {name: cache, emptyDir: {}}
  - {name: run, emptyDir: {}}
```

```bash
k apply -f /opt/course/8/debug.yaml 2> /opt/course/8/denied.txt
k -n scoring get deploy,pods
```

**Remember**
- `restricted` needs four settings: `runAsNonRoot: true`, `allowPrivilegeEscalation: false`, `capabilities.drop: ["ALL"]` and `seccompProfile.type: RuntimeDefault`.
- `allowPrivilegeEscalation` and `capabilities` exist only at container level. The other two can be set at Pod level.
- `runAsNonRoot` only checks the user. An image that runs as root also needs `runAsUser`, otherwise the container does not start.
- `enforce` does not stop running Pods, and a Deployment that violates it is still accepted. Its new Pods are missing; the reason is in `k -n scoring get events` or `k describe rs`.
- The warning names every missing setting. No warning means the Pod meets the standard, not that it works. Check that it is `Running`.
- The nginx image expects to start as root. As another user it cannot write to `/var/cache/nginx` and `/var/run` and ends in `CrashLoopBackOff`; `k logs` names the path. An `emptyDir` volume is writable for every user.
- `READY 1/1` on a Deployment can still be the old Pod. Use `k rollout status` and look at the Pods.
- `k label --dry-run=server --overwrite ns scoring pod-security.kubernetes.io/enforce=restricted` lists the Pods that would violate a stricter level.

## Task 9

```bash
ssh cks-node1
sudo vim /etc/falco/falco_rules.local.yaml
```

```yaml
- rule: Credential File Read
  desc: A process in a container read a credential file
  condition: open_read and container and (fd.name = /etc/shadow or fd.name startswith /etc/bank/)
  output: Credential file read (time=%evt.time user=%user.name container_id=%container.id container_name=%container.name file=%fd.name command=%proc.cmdline)
  priority: WARNING
```

```bash
sudo vim /etc/falco/falco.yaml      # rule_matching: first  ->  rule_matching: all
sudo falco -V /etc/falco/falco_rules.yaml -V /etc/falco/falco_rules.local.yaml
sudo systemctl restart falco
systemctl is-active falco-modern-bpf
exit

k -n fraud exec deploy/fraud-scan -- cat /etc/shadow
ssh cks-node1 'sudo journalctl -u falco-modern-bpf -o cat | grep "Credential file read" | grep "cat /etc/shadow" | tail -1' > /opt/course/9/alert.txt
cat /opt/course/9/alert.txt
```

**Remember**
- The order matters: rule, restart, trigger, save. A read from before the restart gives no alert.
- With `rule_matching: first`, the default, only the first matching rule raises an alert. The default rule `Read sensitive file untrusted` is loaded earlier and hides yours for `/etc/shadow`. Set `all`, or disable the default rule with `enabled: false` and `override: {enabled: replace}`.
- If your rule seems silent, search the log for the file name instead of your text. An alert from another rule shows that it was hidden.
- Filter the log for your own output text when you save the alert.
- On some exam machines Falco logs to `/var/log/syslog`. Use `sudo grep "<your text>" /var/log/syslog | tail -1 > <file>` there.
- Your shell opens the file after `>`, not `sudo`. If the directory belongs to root, use `| sudo tee <file>`.

## Task 10

```yaml
apiVersion: v1
kind: Pod
metadata:
  name: doc-portal
  namespace: identity
  labels:
    app: doc-portal
spec:
  terminationGracePeriodSeconds: 1
  securityContext:
    runAsNonRoot: true
    runAsUser: 101
  containers:
  - name: web
    image: nginx:1.28
    ports:
    - containerPort: 80
    securityContext:
      readOnlyRootFilesystem: true
      allowPrivilegeEscalation: false
    volumeMounts:
    - {name: web-tmp, mountPath: /tmp}
    - {name: cache, mountPath: /var/cache/nginx}
    - {name: run, mountPath: /var/run}
  - name: heartbeat
    image: busybox:1.37
    command: ["sh", "-c", "while true; do date > /tmp/heartbeat; sleep 5; done"]
    securityContext:
      readOnlyRootFilesystem: true
      allowPrivilegeEscalation: false
    volumeMounts:
    - {name: heartbeat-tmp, mountPath: /tmp}
  volumes:
  - {name: web-tmp, emptyDir: {}}
  - {name: cache, emptyDir: {}}
  - {name: run, emptyDir: {}}
  - {name: heartbeat-tmp, emptyDir: {}}
```

```bash
k replace --force -f /opt/course/10/pod.yaml
k -n identity get pod doc-portal
k -n identity exec doc-portal -c web -- touch /var/tmp/test 2> /opt/course/10/proof.txt
```

**Remember**
- `runAsUser` and `runAsNonRoot` work at Pod and container level. `readOnlyRootFilesystem` and `allowPrivilegeEscalation` exist only at container level, so set them for every container.
- `Permission denied` comes from file permissions, `Read-only file system` from the read-only root filesystem. Only the second proves that the setting works.
- `runAsNonRoot` alone does not choose a user. The nginx image starts as root, so it also needs `runAsUser: 101`.
- Most Pod fields cannot be changed. `k replace --force` deletes and recreates the Pod.
- To find the paths an application writes to, set the read-only filesystem and read `k logs`.
- Compare the finished Pod with the task line by line. One missing line costs the whole question.

## Task 11

```bash
ssh cks-node1
sudo mkdir -p /var/lib/kubelet/seccomp/profiles
sudo vim /var/lib/kubelet/seccomp/profiles/transfer-restrict.json
```

```json
{
  "defaultAction": "SCMP_ACT_ALLOW",
  "syscalls": [
    {
      "names": ["unshare", "ptrace", "mount", "umount2", "pivot_root", "chmod", "fchmod", "fchmodat"],
      "action": "SCMP_ACT_ERRNO"
    }
  ]
}
```

```yaml
apiVersion: v1
kind: Pod
metadata:
  name: transfer-agent
  namespace: wires
spec:
  nodeName: cks-node1
  securityContext:
    seccompProfile:
      type: Localhost
      localhostProfile: profiles/transfer-restrict.json
  containers:
  - name: transfer-agent
    image: nginx:1.28
```

```bash
k -n wires exec transfer-agent -- chmod 600 /etc/nginx/nginx.conf 2> /opt/course/11/blocked.txt
```

**Remember**
- `localhostProfile` is relative to `/var/lib/kubelet/seccomp`.
- The file must be on the node where the Pod runs. A `nodeSelector` works as well as `nodeName`.
- If the profile is missing or invalid, the container does not start; `k describe pod` gives the reason.
- `k exec <pod> -- grep Seccomp /proc/1/status` shows `2` when a filter is active.

## Task 12

```bash
./lab.sh ssh cks-cilium
k -n orbit get pods -o wide
k -n orbit exec probe -- curl -s -m 3 http://10.66.0.21:7070      # works before the policy
```

```yaml
apiVersion: cilium.io/v2
kind: CiliumNetworkPolicy
metadata:
  name: default
  namespace: orbit
spec:
  endpointSelector: {}        # every Pod in orbit
  egress:
  - toCIDR:
    - 0.0.0.0/0               # everything outside the cluster
  - toEndpoints:
    - {}                      # Pods in the same Namespace
  - toEndpoints:
    - matchLabels:
        io.kubernetes.pod.namespace: kube-system
  egressDeny:
  - toCIDR:
    - 10.66.0.21/32
    toPorts:                  # no dash: same rule, so address AND port must match
    - ports:
      - port: "7070"
        protocol: TCP
```

```bash
k apply -f cnp.yaml
k -n orbit get cnp        # VALID must be True

k -n orbit exec probe -- curl -sS -m 3 http://10.66.0.21:7070 2> /opt/course/12/blocked.txt
k -n orbit exec probe -- curl -s -m 3 http://10.66.0.21:7071
k -n orbit exec probe -- curl -s -m 3 http://10.66.0.22:7070
k -n orbit exec probe -- curl -sI -m 3 http://web.orbit             # DNS and same Namespace
k -n orbit exec probe -- curl -sI -m 5 https://kubernetes.io
```

**Remember**
- Every `-` directly below `egress` or `egressDeny` starts a new rule. Rules are joined with OR, the fields inside one rule with AND.
- With a dash before `toPorts`, the deny rule falls apart into two: the whole server, and port 7070 everywhere.
- As soon as one egress rule applies to a Pod, all other egress is denied. A policy with only `egressDeny` therefore blocks everything.
- Deny always wins over allow.
- `toCIDR` means addresses outside the cluster. `0.0.0.0/0` does not include Pods, so these need `toEndpoints`.
- `toEndpoints: [{}]` means all Pods of the same Namespace, not of the whole cluster. For another Namespace, use the label `io.kubernetes.pod.namespace`.
- A single address needs `/32`, and the port is a string in quotes.
- A blocked call hangs until its time limit, so always test with `curl -m 3`.
- `k explain cnp.spec.egressDeny` shows the fields. The Cilium docs have examples under "Layer 3 Policies" and "Deny Policies".

## Task 13

```bash
ssh cks-node1
sudo vim /etc/falco/falco_rules.local.yaml
```

```yaml
- rule: Host SSH Access
  desc: A container accessed files of the host's SSH server
  condition: container and evt.type in (open, openat, openat2) and fd.name startswith /etc/ssh
  output: host_ssh_access file=%fd.name container=%container.id
  priority: WARNING

- rule: Signal Sent
  desc: A process sent a signal
  condition: evt.type = kill
  output: signal_sent signal=%evt.arg.sig target=%evt.arg.pid process=%proc.name container=%container.id
  priority: INFO
```

```bash
sudo falco -V /etc/falco/falco_rules.yaml -V /etc/falco/falco_rules.local.yaml
sudo systemctl restart falco
sudo journalctl -u falco-modern-bpf -f -n 0 | grep -E 'host_ssh|signal_sent'   # wait for both, then Ctrl+C
exit

ssh cks-node1 'sudo timeout 35 journalctl -u falco-modern-bpf -f -n 0' > /opt/course/13/logs
grep -c host_ssh_access /opt/course/13/logs
grep -c signal_sent /opt/course/13/logs
```

**Remember**
- `fd.name` is the full path, `fd.filename` only the last part and `fd.directory` the folder.
- "Access" can be more than reading, so `open_read` alone is too narrow. Without any `evt.type` the rule works too, but Falco warns with `LOAD_NO_EVTTYPE`. That is a performance warning, not an error.
- "Containers" in the task needs `container` in the condition. "All processes" must not have it: `container=host` in an alert means that the process ran on the host.
- Expect many alerts from the host, for example `signal=0` from `systemd-journal`, which only tests whether a process exists. The target is a PID or, if Falco knows the process, its name.
- `%evt.arg.<name>` is an argument of the system call. `sudo falco --list-events | grep kill` shows the names.
- Falco writes priority `INFO` as `Informational` in the log.
- Some exam machines have no Falco service. There you run it yourself: `sudo timeout 35 falco > <file>`.

## Task 14

```yaml
apiVersion: templates.gatekeeper.sh/v1
kind: ConstraintTemplate
metadata:
  name: k8sworkloadlabels
spec:
  crd:
    spec:
      names:
        kind: K8sWorkloadLabels
      validation:
        openAPIV3Schema:
          type: object
          properties:
            labels:
              type: array
              items:
                type: string
  targets:
  - target: admission.k8s.gatekeeper.sh
    rego: |
      package k8sworkloadlabels

      violation[{"msg": msg}] {
        provided := {l | input.review.object.metadata.labels[l]}
        required := {l | l := input.parameters.labels[_]}
        missing := required - provided
        count(missing) > 0
        msg := sprintf("missing labels: %v", [missing])
      }
```

```yaml
apiVersion: constraints.gatekeeper.sh/v1beta1
kind: K8sWorkloadLabels
metadata:
  name: payroll-labels
spec:
  enforcementAction: dryrun       # record only; step 5 changes it to deny
  match:
    kinds:
    - apiGroups: ["apps"]         # Deployments are not in the core group ""
      kinds: ["Deployment"]
    namespaces: ["payroll"]
  parameters:
    labels: ["team", "cost-center"]
```

```bash
k describe k8sworkloadlabels payroll-labels      # wait up to a minute for "Total Violations"
k get k8sworkloadlabels payroll-labels -o jsonpath='{range .status.violations[*]}{.name}{"\n"}{end}' > /opt/course/14/violations.txt
cat /opt/course/14/violations.txt                # archive, bonus, expenses

for d in $(cat /opt/course/14/violations.txt); do
  k -n payroll label deploy $d team=people cost-center=cc-100 --overwrite
done

k edit k8sworkloadlabels payroll-labels          # enforcementAction: deny
k -n payroll create deploy ghost --image=nginx:1.28 2> /opt/course/14/rejection.txt
cat /opt/course/14/rejection.txt
```

**Remember**
- The [Gatekeeper how-to](https://open-policy-agent.github.io/gatekeeper/website/docs/howto/) contains nearly this template. Copy it and change the names.
- `{l | ...}` builds a set, and `required - provided` is what is missing. An object without any labels gives an empty set, not an error.
- `enforcementAction` is `deny` by default. `dryrun` only records violations, `warn` also shows a warning to the user.
- Gatekeeper checks new objects at once. Existing objects are checked by the audit about once a minute, and the result is in the `status` of the constraint. Violations of existing objects are listed with `deny` too, but nothing is deleted.
- Save the violations before you repair the Deployments. The next audit removes them from the status.
- `k label deploy` changes the labels of the Deployment. The labels in `spec.template` belong to its Pods.

## Task 15

There are five faults:

| Where | Fault | Repair |
|---|---|---|
| Constraint | `enforcementAction: warn` only shows a warning | `deny`, or delete the line |
| Constraint | Pods are not in the API group `apps`, so nothing matches | `apiGroups: [""]` |
| Template | `containers[0]` is only the first container | `containers[_]` |
| Template | init containers are not checked | a second rule for `initContainers` |
| Template | an image without a tag is not recognised | a second rule `floating` |

```yaml
    rego: |
      package k8sfixedtags

      violation[{"msg": msg}] {
        all_containers[c]
        floating(c.image)
        msg := sprintf("container %v: image %v has no fixed tag", [c.name, c.image])
      }

      all_containers[c] { c := input.review.object.spec.containers[_] }
      all_containers[c] { c := input.review.object.spec.initContainers[_] }

      floating(image) { endswith(image, ":latest") }
      floating(image) { not contains(image, ":") }
```

```yaml
spec:
  enforcementAction: deny
  match:
    kinds:
    - apiGroups: [""]
      kinds: ["Pod"]
    namespaces: ["depot"]
```

```bash
k apply -f /opt/course/15/template.yaml -f /opt/course/15/constraint.yaml
k -n depot run stray --image=busybox 2> /opt/course/15/rejection.txt     # after a few seconds
cat /opt/course/15/rejection.txt

k -n depot set image deploy/courier busybox=busybox:1.37
k -n depot rollout status deploy/courier
```

**Remember**
- If a policy does nothing, check in this order: `enforcementAction`, `match`, errors in the status of the template, then the Rego.
- `k api-resources | grep -i pod` shows the API group. An empty group is written as `""`.
- `[_]` means "any element", `[0]` only the first.
- Two rules with the same name mean "or". Lines inside one rule mean "and".
- `not contains(image, ":")` also allows digests, because `@sha256:` contains a colon. It misses `registry.local:5000/app`, where the colon belongs to the port. To cover that too, look only at the part after the last `/`:

  ```
  floating(image) {
    parts := split(image, "/")
    not contains(parts[count(parts) - 1], ":")
  }
  ```
- The policy checks Pods, not Deployments. A Deployment with a forbidden image is created, but its ReplicaSet cannot create Pods. `k -n depot get events` shows the reason.

## Task 16

```bash
sudo ss -tlnp                                    # what is listening?
sudo ufw status verbose

sudo ufw default deny incoming
sudo ufw default allow outgoing
sudo ufw allow 22/tcp                            # before you enable ufw
sudo ufw allow from 10.0.0.0/8 to any port 6443 proto tcp
sudo ufw allow from 10.0.0.0/8 to any port 10250 proto tcp
sudo ufw enable                                  # confirm with y

sudo ufw status verbose
sudo ufw status > /opt/metro/reports/ufw-status.txt
cat /opt/metro/reports/ufw-status.txt
k get nodes
```

**Remember**
- Allow SSH before `ufw enable`. The connection you have open may survive, but you cannot open a new one.
- `ufw show added` lists the rules while ufw is still inactive; `ufw status` shows them only when it is active.
- The default policy covers "deny all other incoming traffic". No extra rule is needed.
- `ufw allow 6443` opens the port to everybody. To limit the source, use the long form `from ... to any port ...`.
- ufw uses the first rule that matches. A `deny` placed above an `allow` wins, and a wide `allow` makes a narrower one useless. Delete a rule with `sudo ufw status numbered` and `sudo ufw delete <number>`.
- Save the status last, after all changes.
- `man ufw` has examples for all of this.

## Task 17

```bash
ssh cks-node1
sudo vim /etc/apparmor.d/frontdesk-guard
```

```
#include <tunables/global>

profile frontdesk-guard flags=(attach_disconnected,mediate_deleted) {
  #include <abstractions/base>

  file,
  network,
  capability,
  signal,

  audit deny /var/cache/** w,
  audit deny /etc/nginx/** w,
  audit deny /etc/shadow r,
}
```

```bash
sudo apparmor_parser -r /etc/apparmor.d/frontdesk-guard
sudo aa-status | grep frontdesk
exit

k label node cks-node1 hardening=apparmor
k create deploy frontdesk --image=nginx:1.28 --dry-run=client -o yaml > frontdesk.yaml
vim frontdesk.yaml
k apply -f frontdesk.yaml
```

```yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: frontdesk
  namespace: default
spec:
  replicas: 1
  selector:
    matchLabels:
      app: frontdesk
  template:
    metadata:
      labels:
        app: frontdesk
    spec:
      nodeSelector:
        hardening: apparmor
      containers:
      - name: web                  # "k create deploy" calls it nginx
        image: nginx:1.28
        securityContext:           # container level
          appArmorProfile:
            type: Localhost
            localhostProfile: frontdesk-guard
```

```bash
k get pods -l app=frontdesk        # Error or CrashLoopBackOff is expected
k logs deploy/frontdesk > /opt/course/17/logs
cat /opt/course/17/logs            # sed: couldn't open temporary file /etc/nginx/conf.d/...: Permission denied
```

**Remember**
- The [Kubernetes tutorial](https://kubernetes.io/docs/tutorials/security/apparmor/) has a small profile to copy. On the node, `ls /etc/apparmor.d` shows more examples.
- Start with what is allowed (`file,` allows all file access), then add the `deny` rules. `deny` wins, whatever the order.
- AppArmor blocks everything that no rule allows. Without `network,` or `capability,` the container fails for another reason than the task intends. Without `signal,` it cannot be stopped, and its Pod hangs in `Terminating`.
- `deny` alone blocks without a log entry. "Record" in the task means `audit deny`.
- `/var/cache/**` includes subdirectories, `/var/cache/*` does not.
- Every rule ends with a comma. `sudo apparmor_parser -Q <file>` checks the syntax without loading the profile.
- `localhostProfile` is the name behind `profile`, not the path of the file.
- If the container was never created, `k logs` is empty. Then read `k describe pod`: usually the profile is not loaded on that node, or its name is misspelled.
- A crashed container still has logs. If they are empty because it is just restarting, use `k logs <pod> --previous`.
- The denials are in `sudo journalctl -k | grep DENIED` on `cks-node1`.
