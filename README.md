# service-desk-lab

A small home lab for practicing Tier 1 service desk work end to end: Active Directory account administration, a real ticket queue, and remote support tools, with every task run through a ticket the way it would be at a job.

Certs taught me concepts. Service desk work is tasks: reset a password, unlock an account, provision a new hire, take a remote session, and write it all down where the next tech can find it. This lab is where I do those tasks on my own infrastructure and document them.

## What's running

| Piece | Where | Status |
|---|---|---|
| osTicket v1.18.4 ticket queue | Docker on my VPS, reachable only inside my Tailscale network | Live |
| Windows Server 2022 domain controller (DC01, `millslab.internal`) | Hyper-V on my desktop | Build kit staged, VM build next |
| Windows 10 Pro domain client (win-endpoint) | Hyper-V on my desktop | Running (also serves as my SIEM lab endpoint), domain join next |
| Entra ID tenant (cloud identity half) | Microsoft cloud | Planned, [runbook written](docs/02-entra-id.md) |

## How a task works here

1. A ticket gets opened in osTicket under a real help topic (Password Reset, Account Lockout, New Hire Onboarding, Offboarding, Remote Support, Hardware / Software Issue).
2. I work it with the actual tool: Active Directory Users and Computers or PowerShell on DC01, RDP or Remote Assistance to the endpoint.
3. The ticket gets resolution notes, the work gets screenshots, and the walkthrough lands in [docs/tasks/](docs/tasks/).

## Docs

- [Architecture](docs/00-architecture.md)
- [osTicket deployment](docs/01-osticket-deployment.md)
- Task walkthroughs land in [docs/tasks/](docs/tasks/) as they are done

## Honest scope

- Everyone in the directory is synthetic. The org chart is a fictional small clinic office because that is the environment I want to work in. No real people, no real data.
- This is a lab sized for one person to run and maintain, not a pretend enterprise. The point is real tasks with real tools at honest scale.
- The deployment automation and docs were built with AI assistance. The lab exists so the task work is mine: every task type in the queue is something I practice by hand, and the walkthroughs double as my runbooks for those reps.
