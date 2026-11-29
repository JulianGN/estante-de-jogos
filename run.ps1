<#
.SYNOPSIS
    Atalhos rápidos de execução para o projeto Estante de Jogos.

.DESCRIPTION
    Permite executar tarefas comuns de build, teste, verificação e execução
    sem necessidade do Node/NPM.

.EXAMPLE
    .\run debug          # Abre o jogo no Godot com interface gráfica para teste/debug
    .\run check          # Roda linters (gdlint, gdformat) e testes headless
    .\run build          # Gera o APK Android debug auditado
    .\run install        # Gera o APK e instala direto no celular conectado via USB
    .\run test           # Executa apenas a suíte de testes headless
    .\run format         # Formata todos os arquivos GDScript
#>

param(
    [Parameter(Position = 0)]
    [ValidateSet("debug", "check", "build", "build-release", "build-aab", "engine-template", "install", "test", "format", "help")]
    [string]$Command = "help"
)

$ErrorActionPreference = "Stop"
$ProjectRoot = $PSScriptRoot

function Resolve-GodotExe {
    $candidates = @(
        "$env:LOCALAPPDATA\Microsoft\WinGet\Links\godot.exe",
        "$env:LOCALAPPDATA\WinGet\Links\godot.exe"
    )
    foreach ($cand in $candidates) {
        if (Test-Path $cand) {
            return $cand
        }
    }
    $cmd = Get-Command "godot.exe" -ErrorAction SilentlyContinue
    if ($cmd) {
        return $cmd.Source
    }
    throw "Executável do Godot GUI (godot.exe) não encontrado em WinGet Links ou PATH."
}

function Resolve-GodotConsole {
    $candidates = @(
        "$env:LOCALAPPDATA\WinGet\Links\godot_console.exe",
        "$env:LOCALAPPDATA\Microsoft\WinGet\Links\godot_console.exe"
    )
    foreach ($cand in $candidates) {
        if (Test-Path $cand) {
            return $cand
        }
    }
    $cmd = Get-Command "godot_console.exe" -ErrorAction SilentlyContinue
    if ($cmd) {
        return $cmd.Source
    }
    return (Resolve-GodotExe)
}

function Resolve-PythonTool([string]$ToolName) {
    $cmd = Get-Command $ToolName -ErrorAction SilentlyContinue
    if ($cmd) {
        return $cmd.Source
    }
    $localPackage = Join-Path $env:LOCALAPPDATA "Packages\PythonSoftwareFoundation.Python.3.11_qbz5n2kfra8p0\LocalCache\local-packages\Python311\Scripts\$ToolName.exe"
    if (Test-Path $localPackage) {
        return $localPackage
    }
    throw "Ferramenta Python '$ToolName' não encontrada no PATH nem no WindowsApps."
}

switch ($Command) {
    "debug" {
        $godot = Resolve-GodotExe
        Write-Host "==> Iniciando Estante de Jogos em modo Debug..." -ForegroundColor Cyan
        & $godot --path $ProjectRoot
    }
    "check" {
        & "$ProjectRoot\tools\check.ps1"
    }
    "build" {
        & "$ProjectRoot\tools\build_android.ps1"
    }
    "build-release" {
        & "$ProjectRoot\tools\build_android.ps1" -Release -Arm64
    }
    "build-aab" {
        & "$ProjectRoot\tools\build_android.ps1" -Aab
    }
    "engine-template" {
        & "$ProjectRoot\tools\build_engine_templates.ps1"
    }
    "install" {
        & "$ProjectRoot\tools\build_android.ps1" -Install
    }
    "test" {
        $godotConsole = Resolve-GodotConsole
        Write-Host "==> Executando testes headless..." -ForegroundColor Cyan
        & $godotConsole --headless --path $ProjectRoot -s res://tests/run_tests.gd
    }
    "format" {
        $gdformat = Resolve-PythonTool "gdformat"
        Write-Host "==> Formatando arquivos GDScript com gdformat..." -ForegroundColor Cyan
        $gdDirs = @("core", "games", "shared", "tests") | Where-Object { Test-Path (Join-Path $ProjectRoot $_) } | ForEach-Object { Join-Path $ProjectRoot $_ }
        & $gdformat @gdDirs
    }
    default {
        Write-Host "`nEstante de Jogos — Atalhos disponíveis:" -ForegroundColor Yellow
        Write-Host "  .\run debug           - Abre o jogo no Godot com interface gráfica para teste/debug"
        Write-Host "  .\run check           - Roda linters (gdlint, gdformat) e testes headless"
        Write-Host "  .\run build           - Gera o APK Android debug universal"
        Write-Host "  .\run build-release   - Gera o APK Android release Arm64 enxuto (0 permissões)"
        Write-Host "  .\run build-aab       - Gera o App Bundle (.aab) para a Play Store"
        Write-Host "  .\run engine-template - Compila template Release enxuto do Godot (builds/engine/)"
        Write-Host "  .\run install         - Gera o APK e instala direto no celular conectado via USB"
        Write-Host "  .\run test            - Executa apenas a suíte de testes unitários/integração"
        Write-Host "  .\run format          - Formata todos os scripts GDScript do projeto"
        Write-Host ""
    }
}
