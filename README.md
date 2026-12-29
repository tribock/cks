# CKS practice lab

A local Kubernetes cluster with 17 hands-on tasks for the Certified Kubernetes Security Specialist (CKS) exam. A script creates the VMs, sets up each task and marks your answers.

## Tasks

| Task | Topic |
|---|---|
| 1 | AppArmor: load and use a profile |
| 2 | AppArmor: repair and tighten a profile |
| 3 | Falco: write a rule and stop the offender |
| 4 | Falco: repair a rule file and change a default rule |
| 5 | Cosign: sign and verify manifests |
| 6 | Istio: enforce mutual TLS |
| 7 | OPA Gatekeeper: allow only trusted registries |
| 8 | Pod Security Standards |
| 9 | Falco: write a rule and capture its alert |
| 10 | Immutable containers |
| 11 | Seccomp: block system calls |
| 12 | Cilium: restrict access to a metadata server |
| 13 | Falco: write two rules and record the alerts |
| 14 | OPA Gatekeeper: require labels |
| 15 | OPA Gatekeeper: repair a policy |
| 16 | Host firewall with ufw |
| 17 | AppArmor: write a profile and use it |

## Requirements

- An x86-64 Linux computer. The lab has only been used on Linux so far.
- VirtualBox 7 (used with 7.2), with hardware virtualisation enabled in the BIOS or UEFI.
- `genisoimage`, `curl`, `tar`, `sha256sum` and the OpenSSH client.
- An internet connection. The setup downloads Ubuntu, Kubernetes and the tools for the tasks.
- Free local ports 2210, 2211 and 2212.

| | Memory for VMs | Disk space |
|---|---|---|
| Main cluster (all tasks except 12) | 5.5 GB | about 15 GB |
| With the extra cluster for task 12 | 8.5 GB | about 20 GB |

Each VM uses 2 CPUs. Its disk can grow to 25 GB.

On Ubuntu or Debian, install the tools with:

```bash
sudo apt install genisoimage curl openssh-client
```

Get VirtualBox from [virtualbox.org](https://www.virtualbox.org/wiki/Linux_Downloads) or your distribution. The lab itself needs no `sudo` on your computer and does not touch your `~/.kube/config`.

## Quick start

Clone this repository, then run in its folder:

```bash
cd lab
./lab.sh create        # create the VMs and the cluster, needed only once
./lab.sh task 1        # set up task 1
./lab.sh ssh cks-cp    # open a terminal and solve the task
./lab.sh check 1       # back on your computer: mark your answer
```

The task texts are in [lab/QUESTIONS.md](lab/QUESTIONS.md). Aim for 8 minutes per task and use only the documentation allowed in the exam. The [solutions](lab/SOLUTIONS.md) cover every task, so try it yourself first.

## Commands

Run these in `lab/`:

| Command | What it does |
|---|---|
| `./lab.sh create` | Creates the main cluster |
| `./lab.sh start` / `stop` | Starts the main cluster / shuts down all VMs |
| `./lab.sh status` | Shows the state of the VMs |
| `./lab.sh ssh [node]` | Opens a shell, on `cks-cp` by default |
| `./lab.sh task N` | Sets up task N. **Deletes your earlier work on it** |
| `./lab.sh check N` | Marks task N |
| `./lab.sh destroy` | Deletes all VMs and their disks |
| `./lab.sh destroy-cilium` | Deletes only the VM for task 12 |

## The machines

| VM | Role |
|---|---|
| `cks-cp` | Control plane. Work here as user `candidate` |
| `cks-node1` | Worker, and the only node with Falco. Reach it from `cks-cp` with `ssh cks-node1` |
| `cks-cilium` | Separate one-node cluster for task 12 |

The first `./lab.sh task 12` creates `cks-cilium`, which takes about 10 minutes. `./lab.sh start` does not start this VM; `./lab.sh task 12` does, and resets the task.

Good to know:

- Tasks 3, 4, 9 and 13 share one Falco installation. Setting up any of them resets your Falco rules.
- The first setup of tasks 5, 6 and 7 downloads the tool it needs. Tasks 14 and 15 use Gatekeeper too, like task 7.
- Task 16 turns on a firewall on `cks-cp`. If you lock yourself out of SSH, the lab turns it off again after about two minutes.
- Without the options given in task 5, Cosign may publish your signature in Sigstore's public transparency log.
- Software versions and memory sizes are set at the top of [lab/lab.sh](lab/lab.sh).

## Troubleshooting

| Problem | What to do |
|---|---|
| `missing tool: ...` | Install the tool, see [Requirements](#requirements) |
| A VM does not come up | Read `lab/.state/<vm>/console.log` |
| `create` was interrupted | Run `./lab.sh destroy`, then `./lab.sh create` |
| Setting up `cks-cilium` was interrupted | Run `./lab.sh destroy-cilium`, then `./lab.sh task 12` |

To remove everything, run `./lab.sh destroy`, then delete `lab/.state/`. That folder holds the downloaded Ubuntu image and the lab's SSH key. Never publish it.

## Security

The VMs are for practice only. Some tasks deliberately set up insecure workloads, and the user `candidate` has `sudo` without a password. SSH is reachable only from your own computer.

## Using Claude Code

[CLAUDE.md](CLAUDE.md) tells [Claude Code](https://claude.com/claude-code) how to coach you: hints first, full solutions only when you ask. Keep your own progress notes in `CLAUDE.local.md`, which Git ignores.

## Disclaimer

This is an unofficial project. It is not affiliated with or endorsed by the Linux Foundation or the CNCF.
