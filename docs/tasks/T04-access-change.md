# T04: Access change request

**Ticket** #978947 (Report a Problem / Access Issue): front office user covering clinical intake for a month, gets access denied on the clinical share, names his manager as approver.

## Work

The request arrived as "access denied on a share" but the fix is a role-group membership, not a share permission edit. Check what he has, add the role, let the nesting do the work:

```
$ samba-tool user show dpark | grep -E 'dn:|memberOf'    # before
dn: CN=David Park,OU=Front Office,OU=Staff,OU=MillsLab,DC=millslab,DC=internal
memberOf: CN=SG-FrontOffice,OU=Groups,OU=MillsLab,DC=millslab,DC=internal

$ samba-tool group addmembers SG-Clinical dpark
Added members to group SG-Clinical

$ samba-tool user show dpark | grep memberOf             # after
memberOf: CN=SG-FrontOffice,OU=Groups,OU=MillsLab,DC=millslab,DC=internal
memberOf: CN=SG-Clinical,OU=Groups,OU=MillsLab,DC=millslab,DC=internal

$ samba-tool group listmembers DL-ClinicalShare-RW       # the grant he actually inherits
SG-Clinical
```

## Practice notes

- Authorization is recorded in the ticket (manager named in the request). No approval, no change.
- The reply tells him to sign out and back in, because group membership lands in the logon token and stale tokens are the top "you gave me access but it still says denied" call.
- The reply also asks him to open a removal ticket when coverage ends. Temporary access with no end date is permanent access with better PR.
