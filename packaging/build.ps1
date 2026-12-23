param([string]$Compiler = 'ISCC.exe')
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
$stage = Join-Path $env:TEMP ("offcut-" + [guid]::NewGuid())
$bundle = "$stage\bundle"
New-Item -ItemType Directory "$bundle\.runtime" | Out-Null
New-Item -ItemType File "$bundle\.gdignore" | Out-Null
try {
    Get-ChildItem $root -File | Where-Object {
        $_.Name -match '^(project\.godot|.*\.(gd|tscn|ttf|txt|svg))$' -and
        $_.Name -notmatch '(_test|tests)\.gd$'
    } | Copy-Item -Destination $stage
    Copy-Item "$root\audio","$root\items" $stage -Recurse
    Copy-Item "$root\.runtime\windows_release_x86_64.exe" "$bundle\Offcut.exe"
    Copy-Item "$root\.runtime\cloudflared.exe" "$bundle\.runtime"
    Copy-Item "$root\*.txt" $bundle
    Copy-Item "$root\audio\CREDITS.txt" "$bundle\Audio-CREDITS.txt"
    Copy-Item "$PSScriptRoot\export_presets.cfg" $stage
    node "$PSScriptRoot\icon.mjs" "$bundle\Offcut.exe"
    if ($LASTEXITCODE) { throw "Icon generation failed" }
    # rcedit creates a numeric icon group but leaves the template's named
    # group pointing at the old image sizes. Keep just the Offcut group.
    Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class OffcutResources {
    [DllImport("kernel32.dll", CharSet=CharSet.Unicode, SetLastError=true)]
    public static extern IntPtr BeginUpdateResource(string file, bool deleteExisting);
    [DllImport("kernel32.dll", CharSet=CharSet.Unicode, SetLastError=true)]
    public static extern bool UpdateResource(IntPtr handle, IntPtr type, string name, ushort language, IntPtr data, uint size);
    [DllImport("kernel32.dll", CharSet=CharSet.Unicode, SetLastError=true)]
    public static extern bool EndUpdateResource(IntPtr handle, bool discard);
}
'@
    $handle = [OffcutResources]::BeginUpdateResource("$bundle\Offcut.exe", $false)
    if (!$handle) { throw 'Cannot open executable resources' }
    $removed = [OffcutResources]::UpdateResource($handle, [IntPtr]14, 'GODOT_ICON', 1033, [IntPtr]::Zero, 0)
    if (![OffcutResources]::EndUpdateResource($handle, !$removed) -or !$removed) {
        throw 'Cannot remove template icon group'
    }
    $import = Start-Process "$root\.runtime\Godot.exe" -WorkingDirectory $stage -ArgumentList '--headless --import --log-file import.log' -WindowStyle Hidden -Wait -PassThru
    if ($import.ExitCode -or (Select-String -Path "$stage\import.log" -Pattern 'ERROR:')) {
        Get-Content "$stage\import.log"
        throw 'Godot import failed'
    }
    $export = Start-Process "$root\.runtime\Godot.exe" -WorkingDirectory $stage -ArgumentList '--headless --log-file export.log --export-pack Windows bundle/Offcut.pck' -WindowStyle Hidden -Wait -PassThru
    if ($export.ExitCode -or !(Test-Path "$bundle\Offcut.pck") -or (Select-String -Path "$stage\export.log" -Pattern 'ERROR:')) {
        Get-Content "$stage\export.log"
        throw 'Godot export failed'
    }
    Remove-Item -LiteralPath "$bundle\.gdignore"
    & $Compiler /Qp "/DStage=$bundle" "$PSScriptRoot\Offcut.iss"
    if ($LASTEXITCODE) { throw 'Installer compilation failed' }
} finally {
    if ((Split-Path $stage) -eq $env:TEMP -and (Split-Path $stage -Leaf) -match '^offcut-[a-f0-9-]{36}$') {
        Remove-Item -LiteralPath $stage -Recurse -Force -ErrorAction Continue
    }
}
