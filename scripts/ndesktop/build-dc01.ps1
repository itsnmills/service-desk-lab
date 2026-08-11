# build-dc01.ps1 - build the DC01 VM on the Hyper-V host by applying the
# Windows Server 2022 eval image offline with DISM.
#
# Why not just boot the ISO: on a headless Gen2 VM the "Press any key to boot
# from CD" prompt fires in UEFI, before the OS is up, and Hyper-V keystroke
# injection (TypeScancodes) only reaches a running OS. Offline apply skips the
# installer entirely. Same method used to build win-endpoint.
#
# Run elevated on the Hyper-V host:
#   powershell -ExecutionPolicy Bypass -File build-dc01.ps1 -AdminPassword '<password>'

param(
    [Parameter(Mandatory)][string]$AdminPassword,
    [string]$IsoPath      = 'C:\SIEM-Lab\iso\WS2022_EVAL.iso',
    [string]$IsoUrl       = 'https://go.microsoft.com/fwlink/p/?LinkID=2195280',
    [string]$VhdPath      = 'C:\SIEM-Lab\vhd\dc01.vhdx',
    [string]$TemplatePath = 'C:\SIEM-Lab\seed\dc01-unattend.template.xml',
    [string]$VmName       = 'dc01',
    [string]$SwitchName   = 'SIEM-Lab',
    [string]$StaticMac    = '00155D56001E'
)
$ErrorActionPreference = 'Stop'

if (Get-VM -Name $VmName -ErrorAction SilentlyContinue) { throw "VM '$VmName' already exists" }
if (Test-Path $VhdPath) { throw "$VhdPath already exists" }
foreach ($l in 'S','W') {
    if (Get-PSDrive -Name $l -ErrorAction SilentlyContinue) { throw "Drive $l`: is in use; free it first" }
}

# --- 1. ISO ---------------------------------------------------------------
if (-not (Test-Path $IsoPath)) {
    Write-Host "Downloading Server 2022 eval ISO (~4.7 GB)..."
    # curl.exe, not Invoke-WebRequest: IWR dies on console-buffer errors over SSH
    & curl.exe -fSL -o $IsoPath $IsoUrl
    if ($LASTEXITCODE -ne 0) { throw "ISO download failed" }
}

# --- 2. Find the Standard Desktop Experience index ------------------------
$mount    = Mount-DiskImage -ImagePath $IsoPath -PassThru
$isoDrive = ($mount | Get-Volume).DriveLetter
$wim      = "${isoDrive}:\sources\install.wim"
$img = Get-WindowsImage -ImagePath $wim |
       Where-Object ImageName -Match 'Standard.*Desktop' | Select-Object -First 1
if (-not $img) { Dismount-DiskImage -ImagePath $IsoPath | Out-Null; throw "No 'Standard ... Desktop Experience' image in $wim" }
Write-Host "Using image index $($img.ImageIndex): $($img.ImageName)"

# --- 3. VHDX + partitions (diskpart: the PS storage cmdlets refuse to      -
#        format a fresh ESP, and diskpart's auto-created ESP is left RAW,   -
#        so the FAT32 format is explicit) ----------------------------------
New-VHD -Path $VhdPath -SizeBytes 60GB -Dynamic | Out-Null
$dp = @"
select vdisk file="$VhdPath"
attach vdisk
convert gpt
create partition efi size=260
format quick fs=fat32 label=System
assign letter=S
create partition msr size=16
create partition primary
format quick fs=ntfs label=Windows
assign letter=W
exit
"@
$dpFile = Join-Path $env:TEMP 'dc01-diskpart.txt'
Set-Content -Path $dpFile -Value $dp -Encoding ASCII
diskpart /s $dpFile | Out-Host
if (-not (Test-Path 'W:\') -or -not (Test-Path 'S:\')) { throw "diskpart did not produce S: and W:" }

# --- 4. Apply image -------------------------------------------------------
Write-Host "Applying image (several minutes)..."
dism /Apply-Image /ImageFile:$wim /Index:$($img.ImageIndex) /ApplyDir:W:\ | Out-Host
if ($LASTEXITCODE -ne 0) { throw "DISM apply failed" }

# --- 5. Boot files: use the IMAGE's own bcdboot. The host (Win11) copy     -
#        fails against other-version images with "Failure when attempting   -
#        to copy boot files". ----------------------------------------------
& 'W:\Windows\System32\bcdboot.exe' W:\Windows /s S: /f UEFI | Out-Host
if ($LASTEXITCODE -ne 0) { throw "bcdboot failed" }

# --- 6. Unattend (specialize + oobe) into the image -----------------------
$unattend = (Get-Content -Raw $TemplatePath).Replace('__ADMIN_PASSWORD__', $AdminPassword)
New-Item -ItemType Directory -Path 'W:\Windows\Panther' -Force | Out-Null
Set-Content -Path 'W:\Windows\Panther\unattend.xml' -Value $unattend -Encoding UTF8

# --- 7. Detach media ------------------------------------------------------
# diskpart attached the vdisk, so detach with diskpart too
$dp2File = Join-Path $env:TEMP 'dc01-detach.txt'
Set-Content -Path $dp2File -Value "select vdisk file=`"$VhdPath`"`ndetach vdisk`nexit" -Encoding ASCII
diskpart /s $dp2File | Out-Host
Dismount-DiskImage -ImagePath $IsoPath | Out-Null

# --- 8. VM ----------------------------------------------------------------
New-VM -Name $VmName -Generation 2 -MemoryStartupBytes 4GB -VHDPath $VhdPath -SwitchName $SwitchName | Out-Null
Set-VM -Name $VmName -ProcessorCount 2 -DynamicMemory -MemoryMinimumBytes 2GB -MemoryMaximumBytes 6GB `
       -AutomaticCheckpointsEnabled $false -CheckpointType Disabled
Set-VMNetworkAdapter -VMName $VmName -StaticMacAddress $StaticMac
Set-VMFirmware -VMName $VmName -EnableSecureBoot On -SecureBootTemplate MicrosoftWindows
Start-VM -Name $VmName
Write-Host "DC01 started. First boot runs specialize + OOBE passes (a couple of reboots)."
Write-Host "Poll with: Invoke-Command -VMName $VmName -Credential <Administrator cred> { hostname }"
