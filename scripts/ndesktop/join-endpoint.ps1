# join-endpoint.ps1 - point win-endpoint's DNS at DC01 and join the domain,
# straight into the Workstations OU. Then RDP + remote-assistance plumbing.
#
# Run elevated on the Hyper-V host:
#   powershell -File join-endpoint.ps1 -LocalPassword '<labadmin pw>' -DomainPassword '<MILLSLAB\Administrator pw>'

param(
    [Parameter(Mandatory)][string]$LocalPassword,
    [Parameter(Mandatory)][string]$DomainPassword,
    [string]$VmName      = 'win-endpoint',
    [string]$LocalUser   = 'labadmin',
    [string]$DcIp        = '192.168.56.30',
    [string]$DomainName  = 'millslab.internal',
    [string]$NetbiosName = 'MILLSLAB'
)
$ErrorActionPreference = 'Stop'
$lsec  = ConvertTo-SecureString $LocalPassword -AsPlainText -Force
$lcred = New-Object System.Management.Automation.PSCredential($LocalUser, $lsec)
$dsec  = ConvertTo-SecureString $DomainPassword -AsPlainText -Force
$dcred = New-Object System.Management.Automation.PSCredential("$NetbiosName\Administrator", $dsec)

Write-Host "Setting DNS to $DcIp and joining $DomainName..."
Invoke-Command -VMName $VmName -Credential $lcred -ArgumentList $DcIp, $DomainName, $dcred {
    param($Dc, $Domain, $Cred)
    # only the lab NIC (the one carrying 192.168.56.20) gets its DNS changed
    $labIf = (Get-NetIPAddress -AddressFamily IPv4 |
              Where-Object IPAddress -Like '192.168.56.*').InterfaceIndex | Select-Object -First 1
    if (-not $labIf) { throw "no 192.168.56.x interface found" }
    Set-DnsClientServerAddress -InterfaceIndex $labIf -ServerAddresses $Dc
    Resolve-DnsName $Domain -Server $Dc -ErrorAction Stop | Out-Null
    Add-Computer -DomainName $Domain -Credential $Cred `
        -OUPath 'OU=Workstations,OU=MillsLab,DC=millslab,DC=internal' -Force
    Restart-Computer -Force
}

Write-Host "Waiting for $VmName to come back domain-joined..."
Start-Sleep -Seconds 30
$deadline = (Get-Date).AddMinutes(15)
while ($true) {
    try {
        $part = Invoke-Command -VMName $VmName -Credential $dcred -ErrorAction Stop {
            (Get-CimInstance Win32_ComputerSystem).Domain
        }
        if ($part -eq $DomainName) { Write-Host "Joined: $part"; break }
    } catch { Start-Sleep -Seconds 15 }
    if ((Get-Date) -gt $deadline) { throw "Timed out waiting for domain join" }
}

Write-Host "Post-join: RDP access, SG-IT local rights, GPO refresh, Wazuh check..."
Invoke-Command -VMName $VmName -Credential $dcred -ArgumentList $NetbiosName {
    param($Netbios)
    Set-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Terminal Server' -Name fDenyTSConnections -Value 0
    Enable-NetFirewallRule -DisplayGroup 'Remote Desktop'
    foreach ($pair in @(@('Remote Desktop Users', "$Netbios\SG-IT"),
                        @('Remote Desktop Users', "$Netbios\Domain Users"),
                        @('Administrators',       "$Netbios\SG-IT"))) {
        try { Add-LocalGroupMember -Group $pair[0] -Member $pair[1] -ErrorAction Stop }
        catch [Microsoft.PowerShell.Commands.MemberExistsException] {}
    }
    # remote assistance needs its firewall group open too
    Enable-NetFirewallRule -DisplayGroup 'Remote Assistance' -ErrorAction SilentlyContinue
    gpupdate /force | Out-Null
    $wazuh = Get-Service -Name Wazuh* -ErrorAction SilentlyContinue
    "RDP enabled; groups set; Wazuh agent: $($wazuh.Status)"
}
Write-Host "win-endpoint ready."
