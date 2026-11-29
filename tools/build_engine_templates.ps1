<#
.SYNOPSIS
    Compila templates Android enxutos do Godot a partir do código-fonte.

.DESCRIPTION
    Usa o perfil tools/engine/custom_android.py (sem 3D, sem Vulkan, módulos mínimos,
    otimização para tamanho + LTO) para gerar builds/engine/android_release.apk,
    usado pelo preset de exportação Release.

    Pré-requisitos: Python + SCons (pip install --user scons), Android SDK (ANDROID_HOME),
    JDK 17+ (JBR do Android Studio). O NDK exigido pelo Godot é instalado automaticamente
    pelo SCons via sdkmanager, se ausente.

.EXAMPLE
    .\tools\build_engine_templates.ps1                 # arm64 + arm32
    .\tools\build_engine_templates.ps1 -Arch arm64     # apenas arm64 (mais rápido)
#>
param(
    [ValidateSet("arm64", "arm32")]
    [string[]]$Arch = @("arm64", "arm32"),
    [string]$GodotTag = "4.7.2-stable",
    [int]$Jobs = [Environment]::ProcessorCount
)

$ErrorActionPreference = "Stop"
$ProjectRoot = Split-Path -Parent $PSScriptRoot
$ToolchainDir = Join-Path $ProjectRoot ".toolchain"
$GodotSrc = Join-Path $ToolchainDir "godot"
$Profile = Join-Path $ProjectRoot "tools\engine\custom_android.py"
$OutDir = Join-Path $ProjectRoot "builds\engine"

if (-not $env:ANDROID_HOME) {
    $env:ANDROID_HOME = "$env:LOCALAPPDATA\Android\Sdk"
}
if (-not $env:JAVA_HOME) {
    $jbr = "C:\Program Files\Android\Android Studio\jbr"
    if (Test-Path $jbr) { $env:JAVA_HOME = $jbr }
}
if (-not $env:JAVA_HOME) {
    throw "JAVA_HOME não definido e JBR do Android Studio não encontrado."
}

if (-not (Test-Path $GodotSrc)) {
    New-Item -ItemType Directory -Force -Path $ToolchainDir | Out-Null
    Set-Content -Path (Join-Path $ToolchainDir ".gdignore") -Value ""
    Write-Host "==> Clonando Godot $GodotTag..." -ForegroundColor Cyan
    git clone --depth 1 --branch $GodotTag https://github.com/godotengine/godot.git $GodotSrc
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
}

$sconsMatch = Get-ChildItem -Path @(
    "$env:LOCALAPPDATA\Packages\PythonSoftwareFoundation.Python*\LocalCache\local-packages\Python*\Scripts\scons.exe",
    "$env:APPDATA\Python\Python*\Scripts\scons.exe"
) -ErrorAction SilentlyContinue | Select-Object -First 1
if ($sconsMatch) {
    $env:PATH = "$($sconsMatch.DirectoryName);$env:PATH"
}

python -m SCons --version | Out-Null
if ($LASTEXITCODE -ne 0) {
    throw "SCons não encontrado. Instale com: python -m pip install --user scons"
}

Push-Location $GodotSrc
# SCons/Gradle escrevem avisos em stderr; não devem abortar o script (o exit code decide).
$ErrorActionPreference = "Continue"
try {
    if (-not (Test-Path "thirdparty\swappy-frame-pacing\arm64-v8a")) {
        Write-Host "==> Instalando Swappy Frame Pacing..." -ForegroundColor Cyan
        python misc\scripts\install_swappy_android.py
        if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
    }
    $rootGradle = "platform\android\java\build.gradle"
    $gradleContent = [IO.File]::ReadAllText((Resolve-Path $rootGradle), [Text.Encoding]::UTF8)
    if ($gradleContent.Contains("new File(libsDir + target)")) {
        $gradleContent = $gradleContent.Replace("new File(libsDir + target)", "file(libsDir + target)")
        [IO.File]::WriteAllText((Resolve-Path $rootGradle), $gradleContent, (New-Object Text.UTF8Encoding $false))
    }
    $ordered = @("arm32", "arm64") | Where-Object { $Arch -contains $_ }
    for ($i = 0; $i -lt $ordered.Count; $i++) {
        $a = $ordered[$i]
        $isLast = ($i -eq $ordered.Count - 1)
        $genFlag = if ($isLast) { "generate_android_binaries=yes" } else { "generate_android_binaries=no" }
        Write-Host "==> Compilando template_release ($a)..." -ForegroundColor Cyan
        python -m SCons platform=android target=template_release arch=$a "profile=$Profile" $genFlag -j $Jobs
        if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
    }
} finally {
    Pop-Location
}

New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
$built = Join-Path $GodotSrc "bin\android_release.apk"
if (-not (Test-Path $built)) {
    throw "Template não encontrado em $built"
}
Copy-Item $built (Join-Path $OutDir "android_release.apk") -Force
$builtAar = Join-Path $GodotSrc "bin\godot-lib.template_release.aar"
if (Test-Path $builtAar) {
    Copy-Item $builtAar (Join-Path $OutDir "godot-lib.template_release.aar") -Force
}
$sizeMb = [math]::Round((Get-Item (Join-Path $OutDir "android_release.apk")).Length / 1MB, 2)
Write-Host "Template enxuto gerado: builds\engine\android_release.apk ($sizeMb MB)" -ForegroundColor Green

