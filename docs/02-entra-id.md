# Entra ID / Microsoft 365 (cloud half)

Status: planned. The on-prem half runs first; this doc records the tenant plan and the admin runbook so the cloud tasks follow the same ticket-driven pattern.

Health-system service desks are hybrid. The same password reset that touches Active Directory on-prem often has a cloud twin: an Entra ID sign-in block, an MFA method that needs re-registering, a license that was never assigned. Practicing only the on-prem half would be half the job.

## Getting a tenant, once

Ranked by how free they actually are in 2026:

1. **Bare Entra ID tenant, no card.** Sign in to the Azure portal with a personal Microsoft account and create a new tenant (Microsoft Entra ID, free tier). This gives users, groups, role assignments, and security defaults MFA. No mailboxes or Office apps, which is fine: the identity administration is the practice target.
2. **Microsoft 365 Developer Program, worth one eligibility check.** The E5 instant sandbox (16 sample users, full licensing) is now gated behind Visual Studio Professional/Enterprise subscriptions or partner programs, so most individuals no longer qualify. If the eligibility check happens to pass, this is the best environment.
3. **Microsoft 365 Business Basic trial** (one month, card required, cancel before renewal) if practicing license assignment against real mailboxes matters.
4. **Entra ID P1 trial** inside the free tenant, to practice self-service password reset and conditional access without buying anything.

## Admin runbook

Same rule as the on-prem tasks: each one starts as a ticket in the queue and ends with resolution notes.

| Task | Portal path | PowerShell (Microsoft Graph) |
|---|---|---|
| Create a user | Entra admin center, Users, New user | `New-MgUser` |
| Add to group | Groups, select group, Members | `New-MgGroupMember` |
| Reset a password | User, Reset password | `Update-MgUser` with password profile |
| Block sign-in | User, Edit account status | `Update-MgUser -AccountEnabled:$false` |
| Assign a license | User, Licenses | `Set-MgUserLicense` |
| Require MFA re-registration | User, Authentication methods, Require re-register MFA | `Reset-MgUserAuthenticationMethod...` per method |
| Review sign-in logs | Entra, Monitoring, Sign-in logs | `Get-MgAuditLogSignIn` |

Least-privilege detail worth practicing: do the resets from an account holding only the **Helpdesk Administrator** or **Password Administrator** role, not Global Administrator, because that is how a real Tier 1 seat is scoped.

Graph connection for the PowerShell column:

```powershell
Install-Module Microsoft.Graph -Scope CurrentUser
Connect-MgGraph -Scopes "User.ReadWrite.All","Group.ReadWrite.All","AuditLog.Read.All"
```

## Quick Assist note

Quick Assist (the tool an actual health-system desk reaches for first on remote sessions) requires the helper to sign in with a Microsoft account, so it slots into this phase. Until then the lab practices remote support with RDP and classic Windows Remote Assistance, which need no cloud account.
