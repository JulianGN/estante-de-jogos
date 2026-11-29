<#
.SYNOPSIS
    Gera um pacote .pck isolado para um módulo em res://games/<id>/ e exibe o SHA-256.

.EXAMPLE
    .\tools\build_game_pack.ps1 -GameId sudoku -Version 1
#>
param(
    [Parameter(Mandatory = $true)]
    [ValidatePattern("^[a-z0-9_-]+$")]
    [string]$GameId,
    [int]$Version = 1
)

$ErrorActionPreference = "Stop"
$ProjectRoot = Split-Path -Parent $PSScriptRoot
Set-Location $ProjectRoot

$godotConsole = $null
foreach ($pattern in @(
    "$env:LOCALAPPDATA\Microsoft\WinGet\Links\godot_console.exe",
    "$env:LOCALAPPDATA\Microsoft\WinGet\Packages\GodotEngine.GodotEngine*\Godot_*_console.exe"
)) {
    $match = Get-ChildItem -Path $pattern -ErrorAction SilentlyContinue | Sort-Object FullName -Descending | Select-Object -First 1
    if ($match) { $godotConsole = $match.FullName; break }
}
if (-not $godotConsole) { throw "godot_console.exe não encontrado." }

$packsDir = Join-Path $ProjectRoot "builds\packs"
New-Item -ItemType Directory -Force -Path $packsDir | Out-Null
$outPath = Join-Path $packsDir ("{0}-v{1}.pck" -f $GameId, $Version)

Write-Host "==> Empacotando '$GameId' v$Version..." -ForegroundColor Cyan
& $godotConsole --headless --path $ProjectRoot --script res://tools/pack_game.gd -- $GameId $outPath
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

$sizeKb = [math]::Round((Get-Item $outPath).Length / 1KB, 2)
Write-Host "Pacote pronto: $outPath ($sizeKb KB)" -ForegroundColor Green
