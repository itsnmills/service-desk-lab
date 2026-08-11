# populate-ad.ps1 - build the lab org: OUs, groups, users, lockout policy,
# and one GPO (Offer Remote Assistance for the IT group).
#
# Everyone here is synthetic. The org chart is a small fictional clinic front
# office because that's the environment the lab practices for; no real people,
# no real data.
#
# Run elevated on the Hyper-V host:
#   powershell -File populate-ad.ps1 -AdminPassword '<pw>' -UserTempPassword '<pw>' -TechPassword '<pw>'

param(
    [Parameter(Mandatory)][string]$AdminPassword,      # MILLSLAB\Administrator
    [Parameter(Mandatory)][string]$UserTempPassword,   # new-hire default, change at first logon
    [Parameter(Mandatory)][string]$TechPassword,       # for accounts used interactively in demos
    [string]$VmName = 'dc01',
    [string]$NetbiosName = 'MILLSLAB'
)
$ErrorActionPreference = 'Stop'
$sec  = ConvertTo-SecureString $AdminPassword -AsPlainText -Force
$cred = New-Object System.Management.Automation.PSCredential("$NetbiosName\Administrator", $sec)

Invoke-Command -VMName $VmName -Credential $cred -ArgumentList $UserTempPassword, $TechPassword {
    param($TempPw, $TechPw)
    Import-Module ActiveDirectory
    $dn = (Get-ADDomain).DistinguishedName          # DC=millslab,DC=internal
    $upnSuffix = (Get-ADDomain).DNSRoot

    # --- OUs -------------------------------------------------------------
    $ous = @(
        @{Name='MillsLab';        Path=$dn},
        @{Name='Staff';           Path="OU=MillsLab,$dn"},
        @{Name='Clinical';        Path="OU=Staff,OU=MillsLab,$dn"},
        @{Name='Front Office';    Path="OU=Staff,OU=MillsLab,$dn"},
        @{Name='IT';              Path="OU=Staff,OU=MillsLab,$dn"},
        @{Name='Groups';          Path="OU=MillsLab,$dn"},
        @{Name='Service Accounts';Path="OU=MillsLab,$dn"},
        @{Name='Workstations';    Path="OU=MillsLab,$dn"},
        @{Name='Disabled Users';  Path="OU=MillsLab,$dn"}
    )
    foreach ($ou in $ous) {
        if (-not (Get-ADOrganizationalUnit -Filter "Name -eq '$($ou.Name)'" -SearchBase $ou.Path -SearchScope OneLevel -ErrorAction SilentlyContinue)) {
            New-ADOrganizationalUnit -Name $ou.Name -Path $ou.Path -ProtectedFromAccidentalDeletion $false
            Write-Output "OU created: $($ou.Name)"
        }
    }
    $groupsOu = "OU=Groups,OU=MillsLab,$dn"

    # --- Groups (AGDLP: global role groups, domain-local resource group) --
    $globals = 'SG-Clinical','SG-FrontOffice','SG-IT'
    foreach ($g in $globals) {
        if (-not (Get-ADGroup -Filter "Name -eq '$g'" -ErrorAction SilentlyContinue)) {
            New-ADGroup -Name $g -GroupScope Global -GroupCategory Security -Path $groupsOu
            Write-Output "Group created: $g"
        }
    }
    if (-not (Get-ADGroup -Filter "Name -eq 'DL-ClinicalShare-RW'" -ErrorAction SilentlyContinue)) {
        New-ADGroup -Name 'DL-ClinicalShare-RW' -GroupScope DomainLocal -GroupCategory Security -Path $groupsOu
        Add-ADGroupMember -Identity 'DL-ClinicalShare-RW' -Members 'SG-Clinical'
        Write-Output "Group created: DL-ClinicalShare-RW (contains SG-Clinical)"
    }

    # --- Users -----------------------------------------------------------
    # (sam, first, last, ou, group, knownPassword?) - knownPassword accounts
    # are the ones logged into interactively during demos.
    $staff = @(
        @('malvarez','Maria','Alvarez','Clinical','SG-Clinical',$false),
        @('jchen','James','Chen','Clinical','SG-Clinical',$true),
        @('sokafor','Sarah','Okafor','Clinical','SG-Clinical',$false),
        @('etran','Emily','Tran','Clinical','SG-Clinical',$false),
        @('dpark','David','Park','Front Office','SG-FrontOffice',$false),
        @('lnguyen','Lisa','Nguyen','Front Office','SG-FrontOffice',$false),
        @('rhayes','Robert','Hayes','Front Office','SG-FrontOffice',$false),
        @('aruiz','Angela','Ruiz','Front Office','SG-FrontOffice',$false),
        @('kwhite','Karen','White','Clinical','SG-Clinical',$false),
        @('nmills','Noah','Mills','IT','SG-IT',$true)
    )
    foreach ($s in $staff) {
        $sam, $first, $last, $ouName, $group, $known = $s
        if (Get-ADUser -Filter "SamAccountName -eq '$sam'" -ErrorAction SilentlyContinue) { continue }
        $pw = if ($known) { $TechPw } else { $TempPw }
        New-ADUser -Name "$first $last" -GivenName $first -Surname $last `
            -SamAccountName $sam -UserPrincipalName "$sam@$upnSuffix" `
            -EmailAddress "$sam@$upnSuffix" `
            -Path "OU=$ouName,OU=Staff,OU=MillsLab,$dn" `
            -AccountPassword (ConvertTo-SecureString $pw -AsPlainText -Force) `
            -ChangePasswordAtLogon (-not $known) -Enabled $true
        Add-ADGroupMember -Identity $group -Members $sam
        Write-Output "User created: $sam ($first $last) -> $ouName / $group"
    }

    # service account, disabled until something needs it
    if (-not (Get-ADUser -Filter "SamAccountName -eq 'svc-backup'" -ErrorAction SilentlyContinue)) {
        New-ADUser -Name 'svc-backup' -SamAccountName 'svc-backup' `
            -UserPrincipalName "svc-backup@$upnSuffix" `
            -Path "OU=Service Accounts,OU=MillsLab,$dn" `
            -AccountPassword (ConvertTo-SecureString $TechPw -AsPlainText -Force) `
            -PasswordNeverExpires $true -Enabled $false
        Write-Output "Service account created (disabled): svc-backup"
    }

    # --- Account lockout policy (demoable: 5 bad tries locks for 15 min) --
    Set-ADDefaultDomainPasswordPolicy -Identity $upnSuffix `
        -LockoutThreshold 5 -LockoutDuration 00:15:00 -LockoutObservationWindow 00:10:00 `
        -MinPasswordLength 10 -ComplexityEnabled $true
    Write-Output "Lockout policy: 5 attempts / 15 min lockout"

    # --- GPO: Offer Remote Assistance, helpers = SG-IT, on Workstations ---
    $gpoName = 'MillsLab - Offer Remote Assistance'
    if (-not (Get-GPO -Name $gpoName -ErrorAction SilentlyContinue)) {
        $gpo = New-GPO -Name $gpoName
        $ts  = 'HKLM\SOFTWARE\Policies\Microsoft\Windows NT\Terminal Services'
        Set-GPRegistryValue -Name $gpoName -Key $ts -ValueName fAllowUnsolicited            -Type DWord  -Value 1 | Out-Null
        Set-GPRegistryValue -Name $gpoName -Key $ts -ValueName fAllowUnsolicitedFullControl -Type DWord  -Value 1 | Out-Null
        $helpers = (Get-ADDomain).NetBIOSName + '\SG-IT'
        Set-GPRegistryValue -Name $gpoName -Key "$ts\RAUnsolicit" -ValueName $helpers -Type String -Value $helpers | Out-Null
        New-GPLink -Name $gpoName -Target "OU=Workstations,OU=MillsLab,$dn" | Out-Null
        Write-Output "GPO created and linked: $gpoName"
    }

    # --- Summary ---------------------------------------------------------
    Write-Output "`n=== Result ==="
    Write-Output ("OUs:    " + (Get-ADOrganizationalUnit -Filter * -SearchBase "OU=MillsLab,$dn" | Measure-Object).Count)
    Write-Output ("Groups: " + (Get-ADGroup -Filter * -SearchBase $groupsOu | Measure-Object).Count)
    Write-Output ("Users:  " + (Get-ADUser -Filter * -SearchBase "OU=MillsLab,$dn" | Measure-Object).Count)
}
