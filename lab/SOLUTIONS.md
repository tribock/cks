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
