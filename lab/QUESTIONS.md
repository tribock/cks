# CKS practice tasks

Aim for 8 minutes per task. In the exam you may use the [Kubernetes](https://kubernetes.io/docs/), [Falco](https://falco.org/docs/), [Istio](https://istio.io/latest/docs/) and [Cilium](https://docs.cilium.io/) docs, man pages, `--help`, and the links in a task's Quick Reference. Use only those here too.

| Host command | What it does |
|---|---|
| `./lab.sh task N` | Sets up task N, or resets it |
| `./lab.sh ssh cks-cp` | Opens your terminal for the exam |
| `./lab.sh check N` | Marks your answer |

Work on `cks-cp` as user `candidate`. `kubectl` (alias `k`) works there. Use `ssh cks-node1` to reach the worker and `sudo -i` for root. Falco is only on `cks-node1`. Pods can be scheduled on both nodes.

Tasks 3, 4, 9 and 13 share one Falco installation, so setting up any of them resets your Falco rules.

The first setup of tasks 5, 6 and 7 downloads the tool it needs. Tasks 7, 14 and 15 share one Gatekeeper installation, but do not affect each other.

Task 16 turns on a firewall on `cks-cp`. It stays on when you go on to other tasks; `sudo ufw disable` on `cks-cp` turns it off.

Task 12 runs on a cluster of its own, because the main one does not use Cilium. The first `./lab.sh task 12` creates the VM `cks-cilium` (3 GB of memory, about 10 minutes). Work there with `./lab.sh ssh cks-cilium`. To free the memory again, delete only this VM with `./lab.sh destroy-cilium`.

---

## Task 1: AppArmor, load and use a profile

There is an AppArmor profile at `/opt/course/1/app-profile` on `cks-cp`, and a Deployment manifest next to it.

1. Install the profile on node `cks-node1` in enforce mode. It must still be there after a reboot.
2. Write the name of the profile to `/opt/course/1/profile-name` on `cks-cp`.
3. Add the label `security=apparmor` to node `cks-node1`.
4. Change `/opt/course/1/deployment.yaml` so that:
   - its Pods only run on nodes with that label
   - only the container `app` uses the profile; the container `logger` must not
5. Create the Deployment in Namespace `gate`.
6. Run `touch /tmp/test` in container `app` and save the error message to `/opt/course/1/proof` on `cks-cp`.

## Task 2: AppArmor, repair and tighten a profile

Namespace `vault` has two Deployments, `ledger` and `ledger-api`. Both should be confined by the AppArmor profile `ledger-guard`, which is at `/etc/apparmor.d/ledger-guard` on `cks-node1`.

1. The Pod of Deployment `ledger-api` does not start. Find out why and fix the Deployment.
2. The profile currently blocks nothing. Change it so that it is enforced and
   - denies writing to any file below `/etc`
   - denies executing `/usr/bin/curl`
   - records both kinds of denial in the kernel log
3. Both applications must keep writing to `/data/ledger.log`. Do not change their image or command.
4. Save one kernel log line that shows a denied write to `/etc/ledger-backdoor` to `/opt/course/2/denied.log` on `cks-cp`.

## Task 3: Falco, write a rule and stop the offender

One of the Deployments in Namespace `fleet` reads the memory device `/dev/mem`. Falco runs as a systemd service on `cks-node1`.

1. In `/etc/falco/falco_rules.local.yaml`, create a rule named `Memory Device Opened` with priority `CRITICAL`. It must fire when a process in a container opens `/dev/mem` for reading, with exactly this output:

   ```
   Memory device opened (container=<container id> pod=<pod name> ns=<namespace> proc=<full command line>)
   ```
2. Save one alert line to `/opt/course/3/alert.log` on `cks-cp`.
3. Write the ID of the offending container to `/opt/course/3/container-id` on `cks-cp`.
4. Scale the offending Deployment to 0 replicas. Do not change the other Deployments.

Use Falco to find the Pod, not the ConfigMaps. Do not edit `/etc/falco/falco_rules.yaml`.

## Task 4: Falco, repair a rule file and change a default rule

Falco on `cks-node1` no longer starts since a colleague added `/etc/falco/rules.d/platform.yaml`.

1. Fix that file so that Falco starts and its rule `Package Manager In Container` fires with priority `WARNING`. Keep the rule and macro names and the output.
2. Change the default rule `Read sensitive file untrusted`, without editing `/etc/falco/falco_rules.yaml`:
   - priority `ERROR`
   - output with exactly these comma-separated values:

   ```
   time,container-id,container-name,user-name,namespace,pod-name
   ```
3. Collect Falco's alerts for at least 30 seconds and save them to `/opt/course/4/falco.log` on `cks-cp`.

Falco adds fields such as `container_id=...` to the end of each alert by itself. Leave them there.

## Task 5: Cosign, sign and verify manifests

Quick Reference: https://docs.sigstore.dev/cosign/

All files are in `/opt/course/5` on `cks-cp`, where `cosign` is installed.

1. Generate a Cosign key pair with the password `harbor-2027`. Store it as `keys/cosign.key` and `keys/cosign.pub`.
2. Sign the manifest `billing.yaml` with that key and store the signature bundle as `billing.bundle`. Do not change the manifest.
3. Verify the signature with the public key and save the complete output of the verification to `verify.txt`.
4. The directory `vendor` has three manifests, each with a bundle, and the vendor's public key `vendor.pub`. One manifest was changed after it was signed. Write its file name to `tampered`.

This lab does not use a public transparency log. Sign with `--use-signing-config=false --tlog-upload=false` and verify with `--insecure-ignore-tlog=true`.

## Task 6: Istio, enforce mutual TLS

Istio is installed in the cluster. Deployment `teller` in Namespace `clearing` calls the Service `settlement` in the same Namespace. Deployment `outsider` in Namespace `branch` can call it as well and has no sidecar.

1. Enable automatic sidecar injection for Namespace `clearing`. All Pods that run there must have a sidecar.
2. Create a PeerAuthentication `clearing-strict` so that all workloads in Namespace `clearing` accept only mutual TLS.
3. Create a DestinationRule `clearing-mtls` in Namespace `clearing`. Clients must use mutual TLS with the certificates that Istio generates for every Service in that Namespace.
4. Call `http://settlement.clearing.svc.cluster.local` with `curl` from `outsider` and save the error message to `/opt/course/6/refused.txt` on `cks-cp`. The same call from `teller` must still work.

Do not change Namespace `branch`.

## Task 7: OPA Gatekeeper, allow only trusted registries

Quick Reference: https://open-policy-agent.github.io/gatekeeper/website/docs/howto/

Gatekeeper is installed in the cluster.

1. Create a ConstraintTemplate `k8strustedimages` for the kind `K8sTrustedImages`. It takes a parameter `prefixes`, a list of strings. It must reject a Pod if the image of any of its containers or init containers does not start with one of these prefixes.
2. Create a constraint `trusted-images-lending` of that kind. It applies to Pods in Namespace `lending` only and allows these prefixes:
   - `docker.io/library/`
   - `quay.io/lending/`
   - `registry.k8s.io/`
3. Try to create a Pod `intruder` with image `ghcr.io/evil/app:1` in Namespace `lending`. Save the error message to `/opt/course/7/rejection.txt` on `cks-cp`.

## Task 8: Pod Security Standards

Namespace `scoring` has a Deployment `risk-engine`.

1. Configure Namespace `scoring` so that it
   - rejects Pods that violate the `baseline` standard
   - shows a warning for Pods that violate the `restricted` standard
2. Change Deployment `risk-engine` so that its Pods meet the `restricted` standard and run as user ID 1000. Both replicas must be running with the new settings. Do not change the image or the command.
3. Create a Pod `risk-validator` in Namespace `scoring` with image `nginx:1.28`. It must meet the `restricted` standard, run as user ID 1000 and serve the nginx start page on port 80. Do not set a command.
4. Try to create the Pod in `/opt/course/8/debug.yaml` without changing the file. Save the error message to `/opt/course/8/denied.txt` on `cks-cp`.

## Task 9: Falco, write a rule and capture its alert

Deployment `fraud-scan` in Namespace `fraud` runs on `cks-node1`. Falco runs there as a systemd service.

1. In `/etc/falco/falco_rules.local.yaml`, create a rule named `Credential File Read` with priority `WARNING`. It must fire when a process in a container opens `/etc/shadow` or any file below `/etc/bank` for reading, with exactly this output:

   ```
   Credential file read (time=<event time> user=<user name> container_id=<container id> container_name=<container name> file=<file name> command=<full command line>)
   ```
2. A default rule matches some of the same events. Your rule must raise its alert for all of them anyway. You may change `/etc/falco/falco.yaml` for this.
3. Run `cat /etc/shadow` in the Pod of `fraud-scan`.
4. Save the alert for that command, and nothing else, to `/opt/course/9/alert.txt` on `cks-cp`.

Do not edit `/etc/falco/falco_rules.yaml`. Falco adds fields to the end of each alert by itself. Leave them there.

## Task 10: Immutable containers

The Pod `doc-portal` in Namespace `identity` was created from `/opt/course/10/pod.yaml` on `cks-cp`. Change the file and recreate the Pod so that:

1. The Pod may only run as a non-root user and uses user ID 101. Set both at Pod level.
2. Both containers have a read-only root filesystem and cannot gain more privileges than their parent process.
3. Only these paths are writable, each through an `emptyDir` volume:
   - container `web`: `/tmp`, `/var/cache/nginx` and `/var/run`
   - container `heartbeat`: `/tmp`
4. Both containers keep working. Do not change their images or commands.

Then run `touch /var/tmp/test` in container `web` and save the error message to `/opt/course/10/proof.txt` on `cks-cp`.

## Task 11: Seccomp, block system calls

1. Create a seccomp profile at `/var/lib/kubelet/seccomp/profiles/transfer-restrict.json` on `cks-node1`. It allows all system calls except these, which must fail with an error:
   - `unshare`, `ptrace`, `mount`, `umount2`, `pivot_root`
   - `chmod`, `fchmod`, `fchmodat`
2. Create a Pod `transfer-agent` with image `nginx:1.28` in Namespace `wires` that uses this profile. It must be running on `cks-node1`.
3. Run `chmod 600 /etc/nginx/nginx.conf` in the Pod and save the error message to `/opt/course/11/blocked.txt` on `cks-cp`.

## Task 12: Cilium, restrict access to a metadata server

Solve this task on `cks-cilium`.

A metadata server at `http://10.66.0.21:7070` gives nodes access to sensitive data. Pods must not reach it.

1. In Namespace `orbit`, create a CiliumNetworkPolicy named `default` that applies to all Pods in the Namespace:
   - allow egress to `0.0.0.0/0`
   - allow egress to all Pods in the same Namespace
   - allow egress to all Pods in Namespace `kube-system`, which includes DNS
   - deny egress to `10.66.0.21` on port `7070`
2. Call `http://10.66.0.21:7070` with `curl` from Pod `probe` in Namespace `orbit`, with a time limit of 3 seconds. Save the error message to `/opt/course/12/blocked.txt`.

These connections must behave as follows afterwards:

| From `orbit` to | Result |
|---|---|
| `http://10.66.0.21:7071`, the status page of the same server | works |
| `http://10.66.0.22:7070`, another server | works |
| Pods in Namespace `relay` | blocked, because no rule allows it |

Do not change the existing Pods. Incoming connections to `orbit` must keep working.

## Task 13: Falco, write two rules and record the alerts

Falco runs as a systemd service on `cks-node1`. Several Deployments run in Namespace `vigil` on that node.

1. Add two rules to `/etc/falco/falco_rules.local.yaml`. Do not create macros or lists; you may use existing ones.

   `Host SSH Access`, priority `WARNING`: finds all containers that access files whose full path starts with `/etc/ssh`. Its output is exactly:

   ```
   host_ssh_access file=<full path of the file> container=<container id>
   ```

   `Signal Sent`, priority `INFO`: finds all processes that perform a `kill` system call, in containers and on the host. Its output is exactly:

   ```
   signal_sent signal=%evt.arg.sig target=%evt.arg.pid process=<process name> container=<container id>
   ```
2. Run Falco with both rules for at least 30 seconds and save the alerts to `/opt/course/13/logs` on `cks-cp`.

Do not edit `/etc/falco/falco_rules.yaml`. Falco adds fields to the end of each alert by itself. Leave them there.

## Task 14: OPA Gatekeeper, require labels

Quick Reference: https://open-policy-agent.github.io/gatekeeper/website/docs/howto/ and https://open-policy-agent.github.io/gatekeeper/website/docs/violations/

Gatekeeper is installed in the cluster. Five Deployments run in Namespace `payroll`. The new policy must not break them, so introduce it in steps.

1. Create a ConstraintTemplate `k8sworkloadlabels` for the kind `K8sWorkloadLabels`. It takes a parameter `labels`, a list of strings. It must report an object that lacks one or more of these labels in its own metadata. The message must name the missing labels, and only those.
2. Create a constraint `payroll-labels` of that kind. It applies to Deployments in Namespace `payroll` only and requires the labels `team` and `cost-center`. For now, it must only record violations and not reject anything.
3. Write the names of all existing Deployments that violate the policy to `/opt/course/14/violations.txt` on `cks-cp`, one per line.
4. Give these Deployments the missing labels, with the values `team=people` and `cost-center=cc-100`. Keep their other labels.
5. Change the constraint so that it rejects violations.
6. Try to create a Deployment `ghost` without these labels in Namespace `payroll`. Save the error message to `/opt/course/14/rejection.txt` on `cks-cp`.

## Task 15: OPA Gatekeeper, repair a policy

Quick Reference: https://open-policy-agent.github.io/gatekeeper/website/docs/howto/

A colleague wrote the ConstraintTemplate `k8sfixedtags` and the constraint `fixed-tags-depot`. Both are active in the cluster, and their manifests are in `/opt/course/15` on `cks-cp`. The policy does not reject anything.

1. Repair the template and the constraint, and keep their names. In Namespace `depot`, the policy must reject every Pod in which any container or init container uses an image
   - with the tag `latest`, or
   - without a tag, such as `busybox`

   Images with another tag or with a digest (`busybox@sha256:...`) must stay allowed. Other Namespaces must not be affected.
2. Try to create a Pod `stray` with image `busybox` in Namespace `depot`. Save the error message to `/opt/course/15/rejection.txt` on `cks-cp`.
3. Deployment `courier` in Namespace `depot` violates the policy. Change its image to `busybox:1.37`. Both replicas must be running with the new image.

## Task 16: Host firewall with ufw

A port scan of the node `cks-cp` found services that must not be reachable from outside the internal network. The node has no active firewall rules.

Do all of this on `cks-cp`:

1. Set the default policy of `ufw` to deny incoming and allow outgoing traffic.
2. Allow incoming SSH connections on port 22 from any source.
3. Allow incoming traffic on port 6443 (Kubernetes API server) only from the subnet `10.0.0.0/8`.
4. Allow incoming traffic on port 10250 (kubelet) only from the subnet `10.0.0.0/8`.
5. Deny all other incoming traffic.
6. Enable `ufw`, if it is not enabled yet. Do not lose your SSH access.
7. Save the current status of the `ufw` rules to `/opt/metro/reports/ufw-status.txt`.

The cluster must keep working. If you lock yourself out, wait two minutes: the lab turns `ufw` off again when no rule allows SSH. The exam does not do this for you.

## Task 17: AppArmor, write a profile and use it

The web server of the front desk needs to run with fewer rights. There is no AppArmor profile for it yet.

1. On node `cks-node1`, create an AppArmor profile named `frontdesk-guard` in `/etc/apparmor.d`. It must
   - deny writing to any file below `/var/cache` and below `/etc/nginx`
   - deny reading `/etc/shadow`
   - record both kinds of denial in the kernel log
   - allow everything else, including network access
2. Load the profile on `cks-node1` in enforce mode. It must still be there after a reboot.
3. Add the label `hardening=apparmor` to node `cks-node1`.
4. Create a Deployment `frontdesk` in Namespace `default` with
   - one replica
   - a single container `web` with image `nginx:1.28`
   - a node selector for the label `hardening=apparmor`
   - the profile enabled for the container only, not for the whole Pod
5. The Pod may not run properly with this profile. Do not repair it. Write its logs to `/opt/course/17/logs` on `cks-cp`, so that another team can work on the application.
