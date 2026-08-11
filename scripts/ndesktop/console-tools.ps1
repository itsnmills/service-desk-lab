# console-tools.ps1 - drive a Hyper-V VM console with no GUI attached.
# Dot-source on the Hyper-V host:  . .\console-tools.ps1
#
# Why this exists: with no VMConnect window, Msvm_Keyboard's TypeKey/TypeText
# silently drop input (return 0, nothing lands). TypeScancodes is the only
# method that works headless, and the console image is only reachable through
# GetVirtualSystemThumbnailImage (raw RGB565).

$script:HvNs = 'root\virtualization\v2'

function Get-VmCS([string]$VmName) {
    Get-WmiObject -Namespace $script:HvNs -Class Msvm_ComputerSystem -Filter "ElementName='$VmName'"
}

# --- console screenshot (RGB565 thumbnail) --------------------------------
function Get-VmScreenshot {
    param([string]$VmName, [string]$OutFile, [int]$W = 1024, [int]$H = 768)
    Add-Type -AssemblyName System.Drawing
    $vmms = Get-WmiObject -Namespace $script:HvNs -Class Msvm_VirtualSystemManagementService
    $vssd = (Get-VmCS $VmName).GetRelated('Msvm_VirtualSystemSettingData') |
            Where-Object VirtualSystemType -EQ 'Microsoft:Hyper-V:System:Realized'
    $res = $vmms.GetVirtualSystemThumbnailImage($H, $vssd.__PATH, $W)
    if (-not $res.ImageData) {
        # some builds order the args differently; try the documented order too
        $res = $vmms.GetVirtualSystemThumbnailImage($vssd.__PATH, $W, $H)
    }
    if (-not $res.ImageData) { throw "no image data returned for $VmName" }
    # returned array runs 4 bytes LONGER than W*H*2; copy exactly W*H*2 or
    # Marshal.Copy blows up with an AccessViolation
    $bmp  = New-Object System.Drawing.Bitmap($W, $H, [System.Drawing.Imaging.PixelFormat]::Format16bppRgb565)
    $rect = New-Object System.Drawing.Rectangle(0, 0, $W, $H)
    $data = $bmp.LockBits($rect, [System.Drawing.Imaging.ImageLockMode]::WriteOnly, $bmp.PixelFormat)
    [System.Runtime.InteropServices.Marshal]::Copy([byte[]]$res.ImageData, 0, $data.Scan0, $W * $H * 2)
    $bmp.UnlockBits($data)
    $bmp.Save($OutFile, [System.Drawing.Imaging.ImageFormat]::Png)
    $bmp.Dispose()
    Write-Output "saved $OutFile"
}

# --- scancode typing ------------------------------------------------------
$script:ScanMap = @{
    'a'=0x1E;'b'=0x30;'c'=0x2E;'d'=0x20;'e'=0x12;'f'=0x21;'g'=0x22;'h'=0x23;'i'=0x17;
    'j'=0x24;'k'=0x25;'l'=0x26;'m'=0x32;'n'=0x31;'o'=0x18;'p'=0x19;'q'=0x10;'r'=0x13;
    's'=0x1F;'t'=0x14;'u'=0x16;'v'=0x2F;'w'=0x11;'x'=0x2D;'y'=0x15;'z'=0x2C;
    '1'=0x02;'2'=0x03;'3'=0x04;'4'=0x05;'5'=0x06;'6'=0x07;'7'=0x08;'8'=0x09;'9'=0x0A;'0'=0x0B;
    ' '=0x39;'-'=0x0C;'='=0x0D;'['=0x1A;']'=0x1B;';'=0x27;"'"=0x28;'`'=0x29;'\'=0x2B;
    ','=0x33;'.'=0x34;'/'=0x35
}
$script:ShiftMap = @{
    '!'='1';'@'='2';'#'='3';'$'='4';'%'='5';'^'='6';'&'='7';'*'='8';'('='9';')'='0';
    '_'='-';'+'='=';'{'='[';'}'=']';':'=';';'"'="'";'~'='`';'|'='\';'<'=',';'>'='.';'?'='/'
}

function Get-VmKeyboard([string]$VmName) {
    (Get-VmCS $VmName).GetRelated('Msvm_Keyboard') | Select-Object -First 1
}

function Send-VmScancodes([string]$VmName, [byte[]]$Codes) {
    $r = (Get-VmKeyboard $VmName).TypeScancodes($Codes)
    if ($r.ReturnValue -ne 0) { throw "TypeScancodes returned $($r.ReturnValue)" }
}

function Send-VmText {
    param([string]$VmName, [string]$Text, [switch]$Enter)
    $codes = New-Object System.Collections.Generic.List[byte]
    foreach ($ch in $Text.ToCharArray()) {
        $c = [string]$ch
        $shift = $false
        if ($c -cmatch '[A-Z]') { $shift = $true; $c = $c.ToLower() }
        elseif ($script:ShiftMap.ContainsKey($c)) { $shift = $true; $c = $script:ShiftMap[$c] }
        if (-not $script:ScanMap.ContainsKey($c)) { throw "no scancode for '$ch'" }
        $mk = [byte]$script:ScanMap[$c]
        if ($shift) { $codes.Add(0x2A) }
        $codes.Add($mk); $codes.Add($mk -bor 0x80)
        if ($shift) { $codes.Add(0xAA) }
        # flush in small chunks so nothing gets dropped
        if ($codes.Count -ge 48) { Send-VmScancodes $VmName $codes.ToArray(); $codes.Clear(); Start-Sleep -Milliseconds 150 }
    }
    if ($codes.Count) { Send-VmScancodes $VmName $codes.ToArray() }
    if ($Enter) { Start-Sleep -Milliseconds 200; Send-VmScancodes $VmName ([byte[]]@(0x1C, 0x9C)) }
}

function Send-VmKey {
    param([string]$VmName, [ValidateSet('enter','tab','esc','space','down','up','left','right','del')][string]$Key)
    $simple = @{ enter=0x1C; tab=0x0F; esc=0x01; space=0x39 }
    $ext    = @{ down=0x50; up=0x48; left=0x4B; right=0x4D; del=0x53 }
    if ($simple.ContainsKey($Key)) { $mk = [byte]$simple[$Key]; Send-VmScancodes $VmName ([byte[]]@($mk, $mk -bor 0x80)) }
    else { $mk = [byte]$ext[$Key]; Send-VmScancodes $VmName ([byte[]]@(0xE0, $mk, 0xE0, ($mk -bor 0x80))) }
}

function Send-VmCtrlAltDel([string]$VmName) {
    $r = (Get-VmKeyboard $VmName).TypeCtrlAltDel()
    if ($r.ReturnValue -ne 0) { throw "TypeCtrlAltDel returned $($r.ReturnValue)" }
}

# --- run a command in the CONSOLE session (GUI-visible) -------------------
# PowerShell Direct lands in its own session; to put windows on the console
# screen (for screenshots), register a one-shot scheduled task as the
# interactively logged-on user.
function Invoke-InConsoleSession {
    param([string]$VmName, [pscredential]$Credential, [string]$RunAsUser,
          [string]$Command, [int]$WaitSeconds = 8)
    Invoke-Command -VMName $VmName -Credential $Credential -ArgumentList $RunAsUser, $Command, $WaitSeconds {
        param($User, $Cmd, $Wait)
        $enc = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($Cmd))
        $action = New-ScheduledTaskAction -Execute 'powershell.exe' `
                  -Argument "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -EncodedCommand $enc"
        $principal = New-ScheduledTaskPrincipal -UserId $User -LogonType Interactive
        Register-ScheduledTask -TaskName 'LabConsoleRun' -Action $action -Principal $principal -Force | Out-Null
        Start-ScheduledTask -TaskName 'LabConsoleRun'
        Start-Sleep -Seconds $Wait
        Unregister-ScheduledTask -TaskName 'LabConsoleRun' -Confirm:$false
    }
}

# --- full-resolution in-guest screenshot ----------------------------------
function Get-GuestScreenshot {
    param([string]$VmName, [pscredential]$Credential, [string]$RunAsUser, [string]$OutFile,
          [int]$SettleSeconds = 4)
    $capture = 'Add-Type -AssemblyName System.Windows.Forms; Add-Type -AssemblyName System.Drawing; ' +
        '$b=[System.Windows.Forms.SystemInformation]::VirtualScreen; ' +
        '$bmp=New-Object System.Drawing.Bitmap($b.Width,$b.Height); ' +
        '$g=[System.Drawing.Graphics]::FromImage($bmp); ' +
        '$g.CopyFromScreen($b.X,$b.Y,0,0,$bmp.Size); ' +
        'New-Item -ItemType Directory -Path C:\Lab -Force | Out-Null; ' +
        '$bmp.Save(''C:\Lab\console-shot.png'',[System.Drawing.Imaging.ImageFormat]::Png)'
    Invoke-InConsoleSession -VmName $VmName -Credential $Credential -RunAsUser $RunAsUser `
        -Command $capture -WaitSeconds $SettleSeconds
    $s = New-PSSession -VMName $VmName -Credential $Credential
    try { Copy-Item -FromSession $s -Path 'C:\Lab\console-shot.png' -Destination $OutFile }
    finally { Remove-PSSession $s }
    Write-Output "saved $OutFile"
}
