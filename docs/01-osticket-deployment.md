# osTicket deployment

Self-hosted osTicket v1.18.4 in Docker on my VPS. I picked self-hosting over a SaaS free tier because owning the deployment is itself support practice: web server, PHP extensions, database, TLS exposure, backups are all mine to get right.

Files: [scripts/jarvis/Dockerfile](../scripts/jarvis/Dockerfile), [scripts/jarvis/docker-compose.yml](../scripts/jarvis/docker-compose.yml)

## Layout

- **Image:** `php:8.2-apache` plus the extensions osTicket needs (`gd`, `mysqli`, `intl`, `zip`, `opcache`, `gettext`), with the v1.18.4 release zip baked in at build time. Version pinned on purpose.
- **Database:** `mariadb:11.4` with a named volume. Attachments are stored in the database, so the volume covers real ticket data.
- **Config persistence:** `ost-config.php` is a bind mount from the host. The web installer writes the database settings through the mount, so rebuilding the web container does not orphan the install.
- **Exposure:** the container binds to `127.0.0.1:8080` only. `tailscale serve` publishes it as HTTPS inside my tailnet. The public IP has no new open ports, and Apache sees `X-Forwarded-Proto` so PHP knows it is behind TLS (`SetEnvIf X-Forwarded-Proto https HTTPS=on`).

## Install

The web installer was driven headless with curl: fetch `setup/install.php` for the session cookie, then POST the form. Things the installer enforces that are worth knowing:

- The admin agent's email must differ from the system email, or you get a validation error.
- `admin` is rejected as a username outright.
- The table prefix must end with an underscore (`ost_`).

Post-install hardening, per osTicket's own checklist:

- `ost-config.php` back to mode 644,
- `setup/` removed from the webroot,
- `helpdesk_url` in the `ost_config` table updated to the real HTTPS URL so generated links are correct.

## Helpdesk configuration

One department (Support) and help topics matching the task types this lab practices:

Password Reset, Account Lockout, New Hire Onboarding, Offboarding, Remote Support, Hardware / Software Issue.

![Help topics](../screenshots/osticket-help-topics.png)

## Deliberate gaps

- **No outbound email.** The lab domain (`millslab.internal`) is not routable, and the queue is practice, not production. osTicket logs the mail it would have sent. If I ever want real notifications, the fix is SMTP relay credentials in the admin panel, not code.
- **No agents besides me.** One agent account works the whole queue.

## Screenshots

| | |
|---|---|
| ![Portal](../screenshots/osticket-portal-landing.png) | ![Agent login](../screenshots/osticket-agent-login.png) |
| ![Dashboard](../screenshots/osticket-agent-dashboard.png) | ![Help topics](../screenshots/osticket-help-topics.png) |
