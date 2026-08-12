# Running the queue

Operational notes from actually working tickets through osTicket, kept because each one cost a little debugging.

## How tickets enter

Requesters in this lab are synthetic, so tickets are opened through osTicket's ticket API with an IP-scoped API key (the key is bound to the Docker gateway address the web container sees). Each ticket carries the requester's name, a help topic, and a plain-language message; the thread then gets worked and resolved by the agent account like any queue.

Two validation behaviors worth knowing:

- **osTicket DNS-checks the email domain.** Requesters at `@millslab.internal` were rejected outright (`Incomplete client information`) because the lab TLD does not resolve. Ticket identities use `@example.com`, the reserved documentation domain; the directory keeps `@millslab.internal` mail attributes. The mismatch is confined to the queue and noted here instead of hidden.
- **The API wants `message` as a data URI** (`data:text/plain,...`) if you care about the content type.

## Queue configuration deltas from stock

- **Ticket locking disabled** (`autolock_minutes = 0`). Locks exist so two agents do not collide in one thread; this queue has one agent, and the lock's AJAX handshake blocks non-interactive replies.
- **No outbound email on purpose.** There is no SMTP relay configured; replies live in the ticket thread and the reply-to selector is set to "Do Not Email Reply" when resolving. A queue that quietly tries to email `example.com` addresses would be worse than one that says it does not send mail.
- **Sample content removed.** The "osTicket Installed!" ticket and an API probe ticket were cleaned out via SQL (ticket deletion in the UI is a JavaScript modal flow). Multi-table deletes against `ost_ticket`, its thread rows, and cdata, nothing else touched.

## The battery

| Ticket | Topic | Walkthrough |
|---|---|---|
| #314653 | New Hire Onboarding | [T01 provisioning](tasks/T01-new-hire-provisioning.md) |
| #577687 | Password Reset | [T02 password reset](tasks/T02-password-reset.md) |
| #320231 | Account Lockout | [T03 lockout investigation](tasks/T03-account-lockout.md) |
| #978947 | Access Issue | [T04 access change](tasks/T04-access-change.md) |
| #122150 | Offboarding | [T05 offboarding](tasks/T05-offboarding.md) |
| #576226 | Remote Support | [T06 remote administration](tasks/T06-remote-administration.md) |

The queue before and after:

![Open queue](../screenshots/osticket-queue-open.png)

![Resolved queue](../screenshots/osticket-queue-resolved.png)
