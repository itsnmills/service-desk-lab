# T03: Account lockout investigation

**Ticket** #320231 (Account Lockout): user typed his password wrong repeatedly with caps lock on and got locked out, patients waiting at 9.

This one was reproduced for real before it was worked: six bad binds from the workstation, watched the policy trip, then investigated it from the DC side like any other lockout report.

## What the user experienced (reproduced)

```
$ ldapwhoami -x -H ldaps://<dc> -D 'jchen@millslab.internal' -w '<wrong password>'
ldap_bind: Invalid credentials (49)
        ... AcceptSecurityContext error, data 52e ...   # attempts 1-5: wrong password
$ ldapwhoami -x -H ldaps://<dc> -D 'jchen@millslab.internal' -w '<wrong password>'
ldap_bind: Invalid credentials (49)
        ... AcceptSecurityContext error, data 775 ...   # attempt 6: ACCOUNT LOCKED
```

The AD error data codes tell the story by themselves: `52e` is a bad password, `775` is a locked account. The flip happened exactly at the policy threshold (5 attempts).

## Investigation on the DC

Account state:

```
$ ldbsearch -H /var/lib/samba/private/sam.ldb '(samAccountName=jchen)' \
    badPwdCount lockoutTime badPasswordTime
badPwdCount: 5
badPasswordTime: 134310218319479110
lockoutTime: 134310218319479110      # nonzero = locked
```

Evidence from the auth audit log (`log level = 1 auth_audit:3`), which answers *who, from where, when, how many*:

```
$ docker logs samba-dc | grep 'Auth:' | grep jchen | tail -7
Auth: [LDAP,simple bind/TLS] user [MILLSLAB]\[jchen@...] at [15:23:48 UTC] status [NT_STATUS_WRONG_PASSWORD] remote host [ipv4:...]
  (x5, one second apart)
Auth: [LDAP,simple bind/TLS] user [MILLSLAB]\[jchen@...] at [15:23:52 UTC] status [NT_STATUS_ACCOUNT_LOCKED_OUT] remote host [ipv4:...]
```

Five wrong-password attempts in five seconds from one host, then the lockout status. Consistent with the user's own story (fat-fingered retries), not with a spray attack: same source, same account, tight burst, then it stops. That distinction is why the log gets read instead of just clicking unlock.

## Fix and verification

```
$ samba-tool user unlock jchen

$ ldbsearch ... '(samAccountName=jchen)' badPwdCount lockoutTime
lockoutTime: 0
badPwdCount: 0

$ ldapwhoami -x -H ldaps://<dc> -D 'jchen@millslab.internal' -w '<correct password>'
u:MILLSLAB\jchen                     # clean bind after unlock
```

Auth log confirms `NT_STATUS_OK` on the post-unlock sign-in.

## Practice notes

- Unlock and reset are different tools: his password was fine, so it was not touched. Resetting on every lockout trains users to expect resets and doubles the work.
- The policy would have auto-expired the lockout in 15 minutes; unlocking immediately is the service part of service desk.

![Ticket thread](../../screenshots/osticket-ticket-lockout.png)
