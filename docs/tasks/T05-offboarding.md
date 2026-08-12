# T05: Offboarding

**Ticket** #122150 (Offboarding), opened by the manager: front office employee leaving, disable access on his last day.

## Work

Record first, then disable, then strip, then park. Nothing gets deleted on day one.

```
$ samba-tool user show rhayes | grep -E 'dn:|memberOf|userAccountControl'   # record state
dn: CN=Robert Hayes,OU=Front Office,OU=Staff,OU=MillsLab,DC=millslab,DC=internal
userAccountControl: 512
memberOf: CN=SG-FrontOffice,OU=Groups,OU=MillsLab,DC=millslab,DC=internal

$ samba-tool user disable rhayes
$ samba-tool group removemembers SG-FrontOffice rhayes
$ samba-tool user move rhayes 'OU=Disabled Users,OU=MillsLab,DC=millslab,DC=internal'
Moved user "rhayes" into "OU=Disabled Users,OU=MillsLab,DC=millslab,DC=internal"
```

Stamp the object with why, when, who approved, and what happens next, so the next tech does not have to guess:

```
$ ldbmodify -H /var/lib/samba/private/sam.ldb <<'LDIF'
dn: CN=Robert Hayes,OU=Disabled Users,OU=MillsLab,DC=millslab,DC=internal
changetype: modify
replace: description
description: Disabled 2026-08-12 per ticket #122150 (manager: L. Nguyen). Retain 30 days, then delete.
LDIF
```

## Verification

```
$ samba-tool user show rhayes | grep -E 'dn:|userAccountControl|description'
dn: CN=Robert Hayes,OU=Disabled Users,OU=MillsLab,DC=millslab,DC=internal
userAccountControl: 514        # 512 + 2 = normal account, disabled

$ ldapwhoami -x -H ldaps://<dc> -D 'rhayes@millslab.internal' -w '<his password>'
ldap_bind: Invalid credentials (49)
        ... AcceptSecurityContext error, data 533 ...   # 533 = account disabled
```

The bind refusal is the proof that matters: right password or wrong, the directory now says no, and the error data (`533`) says specifically *disabled*, not *bad password* (`52e`) or *locked* (`775`).

## Practice notes

- Disable, strip, park, retain, then delete later. Deleting a user object on day one throws away the SID, group history, and anything only that account can decrypt or own.
- Group removal is part of offboarding even though the account is disabled: a disabled account in privileged groups is a re-enable away from being privileged again.
