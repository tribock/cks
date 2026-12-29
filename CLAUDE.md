# CKS practice lab

Local two-node Kubernetes cluster for practising CKS exam tasks. There are 17 tasks; `README.md` lists their topics. Task 12 (Cilium) has a separate one-node cluster. Everything is in `lab/`.

## How to help

- The user is practising for the exam. Give hints and explain the cause first; show a full solution only when asked.
- Point only to resources allowed in the CKS exam (see the end of this file).
- `lab/SOLUTIONS.md` has the answers to all tasks. Do not reveal answers to tasks the user has not solved yet.
- Do not solve tasks on the VMs for the user. Read-only inspection is fine.
- `./lab.sh task N` resets task N and deletes the user's work on it. `./lab.sh destroy` deletes all VMs, `./lab.sh destroy-cilium` only `cks-cilium`. Run none of them unless asked.
- Personal progress notes belong in `CLAUDE.local.md`, which Git ignores, not in this file.

## Files

| Path | Purpose |
|---|---|
| `README.md` | Requirements and instructions for people using the lab |
| `lab/lab.sh` | Creates and controls the lab; versions are set at the top |
| `lab/QUESTIONS.md` | Task texts |
| `lab/SOLUTIONS.md` | Solutions (spoilers) |
| `lab/tasks/N/setup.sh`, `check.sh` | Set up and mark task N; both run on `cks-cp`, for task 12 on `cks-cilium` |
| `lab/tasks/lib.sh` | Helpers shared by the task scripts |
| `lab/provision-*.sh` | Node, control plane and Falco installation |
| `lab/.state/` | VM disks, SSH key and SSH config; generated, never commit |

## Environment

VirtualBox VMs with Ubuntu 24.04, 2 CPUs each. Versions seen on 2026-12-23: Kubernetes 1.37.4 (kubeadm), containerd 2.2.1, kernel 6.8.0-155. `lab.sh` pins Calico v3.33.1 and Falco 0.45.2, plus Cosign, Istio and Gatekeeper, which the setup of tasks 5, 6 and 7 installs when first needed. Tasks 14 and 15 use Gatekeeper too.

| VM | Role | Internal IP | SSH from the host |
|---|---|---|---|
| `cks-cp` | control plane, also runs Pods (taint removed) | 10.77.0.10 | 127.0.0.1:2210 |
| `cks-node1` | worker, the only node with Falco | 10.77.0.11 | 127.0.0.1:2211 |
| `cks-cilium` | own cluster for task 12, with Cilium 1.20.6 instead of Calico; created by the first `./lab.sh task 12` | 10.77.0.20 | 127.0.0.1:2212 |

- Pod network: 10.244.0.0/16.
- The VM clocks run in UTC, which matters when comparing log times with the host.
- Falco's systemd unit is `falco-modern-bpf`; `journalctl -u falco` shows nothing.
- `./lab.sh start` does not start `cks-cilium`; `./lab.sh task 12` does, and resets the task.
- In task 12 the metadata server is the systemd unit `metadata-server`, in the network namespace `metadata` (10.66.0.21 and .22), so Cilium treats it as outside the cluster.
- Tasks 3, 4, 9 and 13 share one Falco installation. Setting up any of them resets the Falco rules and `falco.yaml`.
- Task 16 puts `ufw` on `cks-cp`. The timer `ufw-rescue` turns it off after one to two minutes if no rule allows SSH. The services `exposed-8088` and `exposed-9100` are there on purpose.
- `rule_matching: first` in `falco.yaml` lets only the first matching rule fire, so a default rule can hide a custom one. This is the obstacle in task 9; do not reveal it before the user has solved the task.

## Access

Run from `lab/` on the host:

```bash
./lab.sh status                          # also: start, stop
./lab.sh ssh cks-cp                      # interactive shell
./lab.sh ssh cks-cp 'kubectl get pods -A' </dev/null   # one command
./lab.sh ssh cks-node1 'sudo aa-status' </dev/null
./lab.sh check N                         # mark task N
```

- The user is `candidate`, with passwordless sudo. The key and SSH config are in `lab/.state/`.
- `kubectl` (alias `k` in interactive shells) works on `cks-cp`. The lab does not touch the host's `~/.kube/config`.
- From `cks-cp`, `ssh cks-node1` works, as in the exam.
- Answer files belong in `/opt/course/N/` on `cks-cp`, for task 16 in `/opt/metro/reports/`.

## Resources allowed in the CKS exam

List: https://docs.linuxfoundation.org/tc-docs/certification/certification-resources-allowed#certified-kubernetes-security-specialist-cks (checked 2026-12-23)

- Relevant here: https://kubernetes.io/docs/, https://falco.org/docs/, https://istio.io/latest/docs/ and https://docs.cilium.io/, plus any links in a task's Quick Reference box.
- The AppArmor docs on GitLab are not listed, although the Kubernetes page links to them.
- Documents installed by the distribution (`/usr/share` and below) are allowed. The man pages are stored there.

For AppArmor:

- https://kubernetes.io/docs/tutorials/security/apparmor/ has an example profile, but does not explain `audit`.
- `man apparmor.d`, section "Rule Qualifiers", explains `audit` and `deny`. Installed on `cks-node1`.
- `sudo grep -rn "audit deny" /etc/apparmor.d` finds real examples on `cks-node1`.

For ufw: no allowed website covers it. `man ufw` on `cks-cp` has all commands of task 16, see the sections "RULE SYNTAX", "EXAMPLES" and "REMOTE MANAGEMENT".
