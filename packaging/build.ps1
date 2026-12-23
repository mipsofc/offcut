param([string]$Compiler = 'ISCC.exe')
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
$stage = Join-Path $env:TEMP ("offcut-" + [guid]::NewGuid())
New-Item -ItemType Directory "$stage\.runtime" | Out-Null
try {
    Get-ChildItem $root -File | Where-Object {
        $_.Name -match '^(project\.godot|.*\.(gd|tscn|ttf|txt|svg))$' -and
        $_.Name -notmatch '(_test|tests)\.gd$'
    } | Copy-Item -Destination $stage
    Copy-Item "$root\audio","$root\items" $stage -Recurse
    Copy-Item "$root\.runtime\Godot.exe" "$stage\Offcut.exe"
    Copy-Item "$root\.runtime\cloudflared.exe" "$stage\.runtime"
    node "$PSScriptRoot\icon.mjs" "$stage\Offcut.exe"
    if ($LASTEXITCODE) { throw "Icon generation failed" }
    $import = Start-Process "$stage\Offcut.exe" -WorkingDirectory $stage -ArgumentList '--headless --import --log-file import.log' -WindowStyle Hidden -Wait -PassThru
    if ($import.ExitCode -or (Select-String -Path "$stage\import.log" -Pattern 'ERROR:')) {
        Get-Content "$stage\import.log"
        throw 'Godot import failed'
    }
    & $Compiler /Qp "/DStage=$stage" "$PSScriptRoot\Offcut.iss"
    if ($LASTEXITCODE) { throw 'Installer compilation failed' }
} finally {
    if ((Split-Path $stage) -eq $env:TEMP -and (Split-Path $stage -Leaf) -match '^offcut-[a-f0-9-]{36}$') {
        Remove-Item -LiteralPath $stage -Recurse -Force -ErrorAction Continue
    }
}
