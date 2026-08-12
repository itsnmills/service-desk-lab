# T06: Remote administration path

**Ticket** #576226 (Remote Support), internal IT task: verify and document the supported remote path for directory administration from the IT workstation, so no directory task ever needs console access to the DC host.

This lab has no Windows endpoints right now, so remote support here means the remote administration a headless directory actually gets: Kerberos, LDAPS, and SSH from the workstation. RDP and Quick Assist against Windows endpoints are covered in the parked Hyper-V half and the Entra plan; claiming them from this ticket would be claiming a thing that was not done.

## The three legs, verified from the workstation

Kerberos (a pinned-KDC `krb5.conf` on the workstation, KDC reached over the tailnet):

```
$ KRB5_CONFIG=krb5-millslab.conf kinit nmills@MILLSLAB.INTERNAL
$ klist
        Principal: nmills@MILLSLAB.INTERNAL
  Issued                Expires               Principal
Aug 12 10:27:10 2026  Aug 12 20:27:09 2026  krbtgt/MILLSLAB.INTERNAL@MILLSLAB.INTERNAL
```

LDAPS for reads, with the DC's own CA pulled from `/var/lib/samba/private/tls/`:

```
$ LDAPTLS_CACERT=millslab-ca.pem LDAPTLS_REQCERT=allow \
    ldapsearch -x -H ldaps://<dc> -D 'nmills@millslab.internal' -W \
    -b 'OU=MillsLab,DC=millslab,DC=internal' '(objectClass=user)' sAMAccountName | grep -c sAMAccountName:
12
```

SSH for changes (`samba-tool` in the DC container):

```
$ ssh <host> docker exec samba-dc samba-tool user list | wc -l
15
```

## Practice notes

- Samba refuses unencrypted simple binds out of the box, which is why everything runs over LDAPS. Good default; the lab keeps it.
- Honest caveat, recorded in the ticket too: the TLS cert names `dc1.millslab.internal` but the connection goes to a tailnet IP, so strict cert checking (`REQCERT=demand`) fails on the name. The production fix is DNS; the lab accepts `allow` knowingly rather than pretending the issue is not there.
- The counts differ on purpose: 12 objects under the MillsLab OU vs 15 domain-wide, because Administrator, Guest, and krbtgt live outside it. Knowing why your own two numbers differ is the difference between running a query and reading one.
