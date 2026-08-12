# T02: Password reset

**Ticket** #577687 (Password Reset), opened by a clinical user back from two weeks off who cannot remember her password.

## Work

Identity first: the reply records that the reset only happened after a callback to the number on file. A reset performed on an email alone is how attackers get in the door, and the habit matters more in a clinic than anywhere.

```
$ samba-tool user setpassword malvarez \
    --newpassword='<new temp password>' --must-change-at-next-login
Changed password OK
```

## Verification

```
$ ldbsearch -H /var/lib/samba/private/sam.ldb '(samAccountName=malvarez)' pwdLastSet
dn: CN=Maria Alvarez,OU=Clinical,OU=Staff,OU=MillsLab,DC=millslab,DC=internal
pwdLastSet: 0        # forced change at next sign-in
```

Honest wrinkle: her `pwdLastSet` was already 0 before the reset, because this synthetic account still carried its onboarding must-change flag (she had never signed in). The reset still rotated the secret itself; in a production directory the before value would be a real timestamp and the flip to 0 would be the visible proof.

## Practice notes

- Temporary password goes to the user out of band, never in the ticket thread.
- The reply pre-empts the next call by stating the policy the new password has to meet (10+ characters, complexity), because "my new password was rejected" is the classic follow-up ticket.
