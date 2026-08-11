# Architecture

Two hosts I already run, doing different jobs.

```
Hetzner VPS (Ubuntu 24.04)                 Desktop (Windows 11, Hyper-V)
+--------------------------------+         +--------------------------------------+
| osTicket 1.18.4 (Docker)       |         |  Internal switch 192.168.56.0/24     |
|   web: php:8.2-apache image    |         |  (isolated, no route to my LAN)      |
|   db:  mariadb:11.4            |         |                                      |
|   bound to 127.0.0.1 only      |         |  DC01  Windows Server 2022           |
|   published via tailscale      |         |    AD DS + DNS, millslab.internal    |
|   serve, HTTPS, tailnet only   |         |    192.168.56.30                     |
+--------------------------------+         |                                      |
                                           |  win-endpoint  Windows 10 Pro 22H2   |
        Tailscale network                  |    domain client, 192.168.56.20      |
   (how my laptop reaches the queue)       |    RDP + Remote Assistance target    |
                                           +--------------------------------------+
```

## Why it is shaped this way

- **Ticket queue on the VPS, not in the VM lab.** The queue should stay up when lab VMs are off, and a technician works tickets from their own workstation anyway. The VPS was already there running other things.
- **Nothing public.** osTicket is bound to localhost inside the VPS and published only through `tailscale serve`, so it is HTTPS inside my tailnet and unreachable from the internet. No ports were opened on the public IP.
- **The Windows side lives on an isolated internal switch.** The same Hyper-V lab runs my Wazuh SIEM project, and its isolation rule (lab traffic never touches the real network) carries over unchanged. The domain controller and client only talk to each other.
- **win-endpoint is shared with the SIEM lab on purpose.** One Windows client is enough. It keeps its Wazuh agent, which means domain events (logons, lockouts) also land in the SIEM, which is a nice bonus for reading Windows security events.

## Credentials

Lab passwords live in untracked local files on the hosts that need them. Nothing in this repo authenticates to anything.
