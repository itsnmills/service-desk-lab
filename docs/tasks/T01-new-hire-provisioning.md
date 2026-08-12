# T01: New hire provisioning

**Ticket** #314653 (New Hire Onboarding), opened by the office manager: new clinical medical assistant starting Monday, needs an account and clinical share access.

## Work

```
$ samba-tool user create pnatarajan '<temp password>' \
    --given-name=Priya --surname=Natarajan \
    --userou='OU=Clinical,OU=Staff,OU=MillsLab' \
    --mail-address=pnatarajan@millslab.internal \
    --must-change-at-next-login
User 'pnatarajan' added successfully

$ samba-tool group addmembers SG-Clinical pnatarajan
Added members to group SG-Clinical
```

Access comes from role-group membership, not direct grants: `SG-Clinical` is inside `DL-ClinicalShare-RW`, the resource group that actually holds the share permission (AGDLP).

## Verification

```
$ samba-tool user show pnatarajan
dn: CN=Priya Natarajan,OU=Clinical,OU=Staff,OU=MillsLab,DC=millslab,DC=internal
...
userPrincipalName: pnatarajan@millslab.internal
pwdLastSet: 0
userAccountControl: 512
memberOf: CN=SG-Clinical,OU=Groups,OU=MillsLab,DC=millslab,DC=internal

$ ldbsearch -H /var/lib/samba/private/sam.ldb '(samAccountName=pnatarajan)' pwdLastSet
pwdLastSet: 0        # 0 = password change forced at first sign-in
```

## Practice notes

- The temporary password never goes in the ticket. The resolution reply says it will be handed over out of band, and that line is the habit worth building.
- `userAccountControl: 512` is a normal enabled account; the forced change rides on `pwdLastSet = 0`, not on a UAC flag.
- Resolved with a summary the manager can read without knowing what an OU is.

![Ticket thread](../../screenshots/osticket-ticket-newhire.png)
