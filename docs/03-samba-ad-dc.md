# Domain controller: Samba AD DC on the VPS

The original plan was a Windows Server 2022 VM under Hyper-V (that build kit is staged in [scripts/ndesktop/](../scripts/ndesktop/) and parse-checked). The lab then moved fully onto the VPS, and the VPS cannot run Windows: no nested virtualization (`/dev/kvm` absent) and not enough disk for a Windows image. The honest alternative that still gives real directory administration is **Samba as an Active Directory domain controller**: a real AD implementation with Kerberos, LDAP, DNS, the AD schema, OUs, groups, GPO containers, and account lockout semantics. Same domain design either way: `millslab.internal`, NetBIOS `MILLSLAB`.

What this trades away, stated plainly: no Windows Server administration story, no ADUC/RSAT screenshots, no RDP-into-Windows practice. The directory task work (provisioning, resets, lockouts, group and OU changes) is real and transfers; the tooling is `samba-tool` and LDAP instead of Microsoft GUIs.

Files: [scripts/samba/](../scripts/samba/)

## Deployment shape

- **Own image**: `ubuntu:24.04` + `samba`, `winbind`, `samba-ad-provision`, plus `ldb-tools`/`ldap-utils` for admin work. Provisioning runs in the entrypoint on first boot, then `samba -i` in the foreground.
- **State in volumes**: `/var/lib/samba` (the directory database) and `/etc/samba`. The container is disposable; the domain is not.
- **Tailnet-only exposure**, same rule as the ticket queue: LDAP 389, LDAPS 636, Kerberos 88, kpasswd 464, and global catalog 3268 are published bound to the Tailscale IP. Nothing on the public interface.
- **Auth audit on**: `log level = 1 auth_audit:3` writes a JSON record for every authentication attempt to the container log. That is the evidence trail the lockout investigation task reads.

## Real problems hit on the way (kept because they are the actual work)

1. **`samba-tool domain provision` died asking for `samba-ad-provision`.** Ubuntu splits the AD schema templates out of the main samba package.
2. **Provision failed with NT `0xC0000022` Access Denied on a clean volume.** Provisioning writes `security.NTACL` extended attributes on sysvol, and writing `security.*` xattrs needs `CAP_SYS_ADMIN`, which Docker does not grant by default. Fix: `cap_add: [SYS_ADMIN]` on the service. That single capability is the price of a DC in a container.
3. **`samba -i` crash-looped: `/usr/sbin/winbindd: Failed to exec child`.** Samba in AD DC mode spawns winbindd and will not run without it (mandatory since 4.8). The `winbind` package was missing from the image.
4. **Kerberos broke after an image rebuild.** The provisioned `krb5.conf` had been copied to `/etc/krb5.conf` on the first container's filesystem, which a rebuild throws away. Also, DNS-based KDC discovery cannot work behind Docker's embedded resolver. Fix: the entrypoint now writes a pinned-KDC `krb5.conf` on every start.

## Verification

In the container: `samba-tool domain level show` reports the forest at 2008 R2 (Samba's default), and `kinit Administrator` gets a ticket.

From my Mac, over the tailnet, which is the actual remote-administration path:

```
$ KRB5_CONFIG=krb5-millslab.conf kinit nmills@MILLSLAB.INTERNAL
$ klist
  Principal: nmills@MILLSLAB.INTERNAL
  Issued                Expires               Principal
  Aug 12 10:13:05 2026  Aug 12 20:13:04 2026  krbtgt/MILLSLAB.INTERNAL@MILLSLAB.INTERNAL

$ LDAPTLS_CACERT=millslab-ca.pem LDAPTLS_REQCERT=allow \
    ldapsearch -x -H ldaps://<dc-tailnet-ip> \
    -D "nmills@millslab.internal" -W \
    -b "OU=Staff,OU=MillsLab,DC=millslab,DC=internal" \
    "(objectClass=user)" sAMAccountName
  ...
  # numEntries: 10
```

Notes on that transcript: Samba refuses plaintext simple binds by default (`BindSimple: Transport encryption required`), which is why the query runs over LDAPS with the DC's CA cert pulled from `/var/lib/samba/private/tls/`. `REQCERT=allow` is there because the certificate names `dc1.millslab.internal` while the connection goes to a bare tailnet IP; the production fix is DNS, the lab accepts the mismatch knowingly.

## Org population

[populate-domain.sh](../scripts/samba/populate-domain.sh) builds the same org the Windows kit would have: `OU=MillsLab` with Staff (Clinical, Front Office, IT), Groups, Service Accounts, Workstations, and Disabled Users OUs; global role groups (`SG-Clinical`, `SG-FrontOffice`, `SG-IT`) plus a domain-local resource group (`DL-ClinicalShare-RW`) containing `SG-Clinical`, which is AGDLP in miniature; ten synthetic staff users (temp passwords, change forced at first logon) and a disabled `svc-backup` service account; and the lockout policy the lockout task depends on: 5 bad attempts, 15 minute lockout, reset window 10 minutes.
