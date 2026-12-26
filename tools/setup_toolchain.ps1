# Creates the build toolchain in Toolchain\:
#   VC6      Visual C++ 6.0 Enterprise (CD1): headers, libraries, tools
#   VC6-SP3  the same tools + SP3 compiler files, only VC98\Bin
# Downloads the original files from the Internet Archive (if missing) and checks their SHA-256. Nothing is installed
# into Windows and no installer is run: files are copied from the ISOs and unpacked from the CAB archives.
param(
    [string]$Downloads = (Join-Path $PSScriptRoot '..\Toolchain\downloads')   # <item>\<file>, as on archive.org
)
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'

$toolchain = Join-Path (Split-Path $PSScriptRoot -Parent) 'Toolchain'
$extracted = Join-Path $toolchain 'extracted'
$vc6 = Join-Path $toolchain 'VC6'
$vc6sp3 = Join-Path $toolchain 'VC6-SP3\VC98\Bin'

# 1. Downloads. SP3 comes from a TechNet disc (August 1999), downloaded whole: archive.org's extraction of single
#    files from inside the ISO fails (503).
$files = @(
    @{ Item = 'en_vs6_ent'; Name = 'en_vs6_ent_cd1.iso'; Sha256 = 'd38250b86c3bef0d8123cade40abd1728a776e22e9633683c3e311a913ae0347' },
    @{ Item = 'ms-technet-tnsb9908'; Name = 'TNSB9908.iso'; Sha256 = 'f3eefbd0b7d7958a44ef63c2bb28bcf75ef8d5adcd2e65082f54fb399004a928' }
)
foreach ($file in $files) {
    $path = Join-Path $Downloads "$($file.Item)\$($file.Name)"
    if (-not (Test-Path $path)) {
        New-Item -ItemType Directory -Force (Split-Path $path) | Out-Null
        Write-Host "Downloading $($file.Name)"
        Invoke-WebRequest "https://archive.org/download/$($file.Item)/$($file.Name)" -OutFile $path `
            -MaximumRetryCount 10 -RetryIntervalSec 60
    }
    if ((Get-FileHash $path -Algorithm SHA256).Hash -ne $file.Sha256) {
        throw "SHA-256 of $path is wrong"
    }
}

# pwsh 7 can fail to mount ISOs, so Windows PowerShell 5.1 does it.
function Use-Iso([string]$iso, [scriptblock]$action) {
    powershell.exe -NoProfile -Command "Mount-DiskImage -ImagePath '$iso'" | Out-Null
    if ($LASTEXITCODE) { throw "mounting $iso failed" }
    $drive = (Get-DiskImage -ImagePath $iso | Get-Volume).DriveLetter
    try {
        & $action "${drive}:"
    } finally {
        powershell.exe -NoProfile -Command "Dismount-DiskImage -ImagePath '$iso'" | Out-Null
    }
}

# 2. VS6 Enterprise CD1. Its tools are also the base of VC6-SP3 (SP3 has no cl.exe of its own).
New-Item -ItemType Directory -Force "$vc6\VC98", "$vc6\Common\MSDev98\Bin", $vc6sp3, $extracted | Out-Null
Use-Iso (Resolve-Path (Join-Path $Downloads 'en_vs6_ent\en_vs6_ent_cd1.iso')) {
    param($disc)
    foreach ($folder in 'Bin', 'Include', 'Lib') {
        Copy-Item -Recurse -Force "$disc\VC98\$folder" "$vc6\VC98"
    }
    Get-ChildItem "$disc\COMMON\MSDEV98\BIN" -File | Copy-Item -Destination "$vc6\Common\MSDev98\Bin" -Force
}
Copy-Item "$vc6\VC98\Bin\*" $vc6sp3 -Force

# 3. SP3 over the CD tools. Part 1 has the back-end c2.dll 12.00.8447 as msvcep.dll; part 5 is cabinet 4 of a spanned
#    set (each part's CAB has the name of the part after it) with c1.dll, c1xx.dll (12.00.8472), link.exe and
#    cvtres.exe; extrac32 without /A extracts the files that are whole in it.
Use-Iso (Resolve-Path (Join-Path $Downloads 'ms-technet-tnsb9908\TNSB9908.iso')) {
    param($disc)
    Copy-Item "$disc\VSTUDIO\SP3\VS6SP3_1.EXE", "$disc\VSTUDIO\SP3\VS6SP3_5.EXE" $extracted -Force
}
Get-ChildItem -Recurse $toolchain -File | Where-Object IsReadOnly | ForEach-Object { $_.IsReadOnly = $false }
# cuts the CAB out of an IExpress installer
$carve = @"
import struct, sys
data = open(sys.argv[1], 'rb').read()
start = data.find(b'MSCF\0\0\0\0')
open(sys.argv[2], 'wb').write(data[start:start + struct.unpack_from('<I', data, start + 8)[0]])
"@
New-Item -ItemType Directory -Force "$extracted\part1", "$extracted\part5", "$extracted\files" | Out-Null
python -I -c $carve "$extracted\VS6SP3_1.EXE" "$extracted\part1.cab"
python -I -c $carve "$extracted\VS6SP3_5.EXE" "$extracted\part5.cab"
expand.exe -F:msvcep.dll "$extracted\part1.cab" "$extracted\part1" | Out-Null
expand.exe -F:* "$extracted\part5.cab" "$extracted\part5" | Out-Null
Copy-Item (Get-ChildItem "$extracted\part5\*.cab").FullName "$extracted\Vs6sp3_4.cab"
Start-Process extrac32.exe -ArgumentList '/Y', '/E', '/L', "`"$extracted\files`"", "`"$extracted\Vs6sp3_4.cab`"" `
    -Wait -NoNewWindow -RedirectStandardOutput "$extracted\extrac32.log"
foreach ($file in 'c1.dll', 'c1xx.dll', 'link.exe', 'cvtres.exe') {
    Copy-Item -Force "$extracted\files\vc98\bin\$file" "$vc6sp3\$file"
}
Copy-Item -Force "$extracted\part1\msvcep.dll" "$vc6sp3\c2.dll"

Remove-Item -Recurse -Force $extracted
Write-Host "Toolchain ready in $toolchain"
