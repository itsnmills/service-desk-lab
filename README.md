# service-desk-lab

A small home lab for practicing Tier 1 service desk work end to end: Active Directory account administration, a real ticket queue, and remote support tools, with every task run through a ticket the way it would be at a job.

Certs taught me concepts. Service desk work is tasks: reset a password, unlock an account, provision a new hire, take a remote session, and write it all down where the next tech can find it. This lab is where I do those tasks on my own infrastructure and document them.

## What's running

| Piece | Where | Status |
|---|---|---|
| osTicket v1.18.4 ticket queue | Docker on my VPS, reachable only inside my Tailscale network | Live |
| Samba Active Directory DC (`millslab.internal`: OUs, groups, users, lockout policy) | Docker on the same VPS, LDAP/Kerberos on the tailnet only | Live |
| Entra ID tenant (cloud identity half) | Microsoft cloud | Planned, [runbook written](docs/02-entra-id.md) |
| Windows Server 2022 + Windows 10 client (Hyper-V) | My desktop | Parked: complete build kit in [scripts/ndesktop/](scripts/ndesktop/), desktop currently out of the lab |

## How a task works here

1. A ticket gets opened in osTicket under a real help topic (Password Reset, Account Lockout, New Hire Onboarding, Offboarding, Remote Support, Hardware / Software Issue).
2. I work it with the actual tool: `samba-tool` and LDAP against the domain controller, over SSH from my workstation, the way headless DCs are actually administered.
3. The ticket gets resolution notes, the work gets screenshots, and the walkthrough lands in [docs/tasks/](docs/tasks/).

## Docs

- [Architecture](docs/00-architecture.md)
- [osTicket deployment](docs/01-osticket-deployment.md)
- [Samba AD DC deployment](docs/03-samba-ad-dc.md)
- [Running the queue](docs/04-running-the-queue.md)
- Task walkthroughs, one per worked ticket:
  [new hire provisioning](docs/tasks/T01-new-hire-provisioning.md),
  [password reset](docs/tasks/T02-password-reset.md),
  [account lockout investigation](docs/tasks/T03-account-lockout.md),
  [access change](docs/tasks/T04-access-change.md),
  [offboarding](docs/tasks/T05-offboarding.md),
  [remote administration](docs/tasks/T06-remote-administration.md)

## Honest scope

- Everyone in the directory is synthetic. The org chart is a fictional small clinic office because that is the environment I want to work in. No real people, no real data.
- This is a lab sized for one person to run and maintain, not a pretend enterprise. The point is real tasks with real tools at honest scale.
- The deployment automation and docs were built with AI assistance. The lab exists so the task work is mine: every task type in the queue is something I practice by hand, and the walkthroughs double as my runbooks for those reps.
