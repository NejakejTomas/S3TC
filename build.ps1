# Builds Original\s3tc.lib with Visual C++ 6.0 SP3 (toolchain: tools\setup_toolchain.ps1).
param(
    [string]$VisualStudio = (Join-Path $PSScriptRoot 'Toolchain\VC6'),        # VC6 root: headers, mspdb60.dll
    [string]$VisualStudioSp3 = (Join-Path $PSScriptRoot 'Toolchain\VC6-SP3')  # VC6 SP3 compiler (only VC98\Bin)
)
$ErrorActionPreference = 'Stop'

if (-not (Test-Path "$VisualStudioSp3\VC98\Bin\cl.exe")) {
    throw "VC6 SP3 not found in '$VisualStudioSp3'. Run tools\setup_toolchain.ps1 or pass -VisualStudioSp3 <path>."
}
$output = Join-Path $PSScriptRoot 'Original'
New-Item -ItemType Directory -Force $output | Out-Null

# The same library in every folder and at any time (checksum.txt): relative names, because the library contains them;
# /Brepro (undocumented): no build time in the objects; lib copies the date of the object files.
# The original's timestamps are 0 too.
$savedPath, $savedInclude = $env:PATH, $env:INCLUDE
$env:PATH = "$VisualStudioSp3\VC98\Bin;$VisualStudio\Common\MSDev98\Bin;$env:PATH"
$env:INCLUDE = "$VisualStudio\VC98\Include"
Push-Location $output
try {
    $objects = @()
    foreach ($source in Get-Content (Join-Path $PSScriptRoot 'sources.txt') | Where-Object { $_ -and $_ -notmatch '^#' }) {
        $object = [IO.Path]::GetFileNameWithoutExtension($source) + '.obj'
        & cl.exe /nologo /Brepro /MT /W3 /O2 /c "/Fo$object" "..\$source"
        if ($LASTEXITCODE) { throw "compile failed: $source" }
        [IO.File]::SetLastWriteTimeUtc("$output\$object", [DateTime]::UnixEpoch)
        $objects += $object
    }
    & link.exe /lib /nologo /Brepro /out:s3tc.lib @objects
    if ($LASTEXITCODE) { throw 's3tc.lib failed' }
} finally {
    Pop-Location
    $env:PATH, $env:INCLUDE = $savedPath, $savedInclude
}
