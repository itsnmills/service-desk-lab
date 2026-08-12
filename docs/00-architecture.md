# Architecture

Everything runs on one Hetzner VPS I already operate, published only inside my Tailscale network. My laptop is the technician seat.

```
Hetzner VPS (Ubuntu 24.04, Docker)
+---------------------------------------------------+
|  osTicket 1.18.4               Samba AD DC        |
|  +-------------------------+   +---------------+  |
|  | web: php:8.2-apache     |   | dc1           |  |
|  | db:  mariadb:11.4       |   | millslab      |  |
|  | 127.0.0.1:8080          |   |   .internal   |  |
|  | -> tailscale serve      |   | Kerberos 88   |  |
|  |    HTTPS, tailnet only  |   | LDAP(S)       |  |
|  +-------------------------+   |   389/636     |  |
|                                | bound to the  |  |
|                                | tailnet IP    |  |
|                                +---------------+  |
+---------------------------------------------------+
                      |
              Tailscale network
                      |
        my Mac: browser (ticket queue),
        kinit / ldapsearch (directory),
        ssh (DC administration)
```

## Why it is shaped this way

- **The queue and the directory are both always-on.** They live on the VPS because it is already up 24/7; a ticket queue on a sometimes-on desktop is a queue you stop using.
- **Nothing public.** osTicket binds to localhost and is published through `tailscale serve` (HTTPS, tailnet only). The DC's LDAP/Kerberos ports bind to the Tailscale IP. The public interface gained zero new open ports from this lab.
- **The DC is Samba, not Windows Server, and that is a stated constraint, not a hidden one.** The VPS has no nested virtualization and no disk budget for a Windows image. Samba AD gives a real domain (Kerberos, LDAP, AD schema, lockout semantics) administered the way headless DCs actually are: over SSH and LDAP. The trade and the parked Windows kit are covered in [the DC writeup](03-samba-ad-dc.md).
- **The technician seat is my Mac** because that mirrors the job: the queue in a browser, credentials and directory queries from the workstation, remote administration of servers you never sit at.

## Retired: the Hyper-V plan

The first architecture put the domain on a Windows Server 2022 VM under Hyper-V on my desktop, with an existing Windows 10 VM as the domain client. The build kit for it ([scripts/ndesktop/](../scripts/ndesktop/)) is complete and parse-checked but parked: the desktop is not part of the lab right now, and the lab standardized on the VPS. If it comes back, that kit builds the Windows half and the Samba DC design maps across (same domain, same org, same tasks).

## Credentials

Lab passwords live in untracked `.env` files on the VPS (mode 600). Nothing in this repo authenticates to anything.
