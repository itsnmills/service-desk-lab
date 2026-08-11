# configure-dc01.ps1 - first-boot configuration of DC01 over PowerShell Direct.
# Static IP, AD DS role, forest promotion for millslab.internal. Needs no
# network path to the VM and no internet: role bits ship on the install image,
# and PowerShell Direct talks over the VMBus.
#
# Run elevated on the Hyper-V host:
#   powershell -File configure-dc01.ps1 -AdminPassword '<pw>' -DsrmPassword '<pw>'

param(
    [Parameter(Mandatory)][string]$AdminPassword,
    [Parameter(Mandatory)][string]$DsrmPassword,
    [string]$VmName     = 'dc01',
    [string]$IpAddress  = '192.168.56.30',
    [int]   $PrefixLen  = 24,
    [string]$DomainName = 'millslab.internal',
    [string]$NetbiosName = 'MILLSLAB'
)
$ErrorActionPreference = 'Stop'
$sec  = ConvertTo-SecureString $AdminPassword -AsPlainText -Force
$cred = New-Object System.Management.Automation.PSCredential('Administrator', $sec)

Write-Host "Waiting for PowerShell Direct on $VmName (first boot takes a while)..."
$deadline = (Get-Date).AddMinutes(40)
while ($true) {
    try {
        $name = Invoke-Command -VMName $VmName -Credential $cred -ErrorAction Stop { $env:COMPUTERNAME }
        if ($name) { Write-Host "Guest is up: $name"; break }
    } catch { Start-Sleep -Seconds 20 }
    if ((Get-Date) -gt $deadline) { throw "Timed out waiting for $VmName" }
}

Write-Host "Setting static IP $IpAddress/$PrefixLen and installing AD DS..."
Invoke-Command -VMName $VmName -Credential $cred -ArgumentList $IpAddress, $PrefixLen {
    param($Ip, $Prefix)
    $if = Get-NetAdapter | Where-Object Status -EQ 'Up' | Sort-Object ifIndex | Select-Object -First 1
    if (-not (Get-NetIPAddress -InterfaceIndex $if.ifIndex -AddressFamily IPv4 |
              Where-Object IPAddress -EQ $Ip)) {
        Get-NetIPAddress -InterfaceIndex $if.ifIndex -AddressFamily IPv4 |
            Where-Object PrefixOrigin -EQ 'Manual' | Remove-NetIPAddress -Confirm:$false -ErrorAction SilentlyContinue
        New-NetIPAddress -InterfaceIndex $if.ifIndex -IPAddress $Ip -PrefixLength $Prefix | Out-Null
    }
    Set-DnsClientServerAddress -InterfaceIndex $if.ifIndex -ServerAddresses 127.0.0.1
    # RDP on, for remote-administration practice later
    Set-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Terminal Server' -Name fDenyTSConnections -Value 0
    Enable-NetFirewallRule -DisplayGroup 'Remote Desktop'
    Install-WindowsFeature AD-Domain-Services, GPMC -IncludeManagementTools | Format-Table -AutoSize | Out-String
}

Write-Host "Promoting to domain controller for $DomainName (VM will reboot)..."
Invoke-Command -VMName $VmName -Credential $cred -ArgumentList $DomainName, $NetbiosName, $DsrmPassword {
    param($Domain, $Netbios, $Dsrm)
    Import-Module ADDSDeployment
    Install-ADDSForest `
        -DomainName $Domain `
        -DomainNetbiosName $Netbios `
        -SafeModeAdministratorPassword (ConvertTo-SecureString $Dsrm -AsPlainText -Force) `
        -InstallDns `
        -Force `
        -WarningAction SilentlyContinue
}

Write-Host "Waiting for the DC to come back and ADWS to answer..."
$dcred = New-Object System.Management.Automation.PSCredential("$NetbiosName\Administrator", $sec)
$deadline = (Get-Date).AddMinutes(30)
while ($true) {
    try {
        $dom = Invoke-Command -VMName $VmName -Credential $dcred -ErrorAction Stop {
            Import-Module ActiveDirectory -ErrorAction Stop
            (Get-ADDomain -ErrorAction Stop).DNSRoot
        }
        if ($dom) { Write-Host "Domain is answering: $dom"; break }
    } catch { Start-Sleep -Seconds 30 }
    if ((Get-Date) -gt $deadline) { throw "Timed out waiting for AD on $VmName" }
}
Write-Host "DC01 promotion complete."
