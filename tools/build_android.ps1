param(
    [switch]$Install,
    [switch]$Release,
    [switch]$Arm64,
    [switch]$Aab,
    [switch]$StockTemplate
)

$ErrorActionPreference = "Stop"

$ProjectRoot = Split-Path -Parent $PSScriptRoot
Set-Location $ProjectRoot

function Resolve-Tool {
    param(
        [string]$ExeName,
        [string[]]$CandidatePaths
    )
    $cmd = Get-Command $ExeName -ErrorAction SilentlyContinue
    if ($cmd) {
        return $cmd.Source
    }
    foreach ($pattern in $CandidatePaths) {
        $match = Get-ChildItem -Path $pattern -ErrorAction SilentlyContinue | Sort-Object FullName -Descending | Select-Object -First 1
        if ($match) {
            return $match.FullName
        }
    }
    throw "Ferramenta obrigatória não encontrada: $ExeName"
}

$godotConsole = Resolve-Tool -ExeName "godot_console" -CandidatePaths @(
    "$env:LOCALAPPDATA\Microsoft\WinGet\Links\godot_console.exe",
    "$env:LOCALAPPDATA\Microsoft\WinGet\Packages\GodotEngine.GodotEngine*\Godot_*_console.exe"
)

$androidSdk = if ($env:ANDROID_HOME) { $env:ANDROID_HOME } else { "$env:LOCALAPPDATA\Android\Sdk" }
if (-not $env:JAVA_HOME) {
    $jbr = "C:\Program Files\Android\Android Studio\jbr"
    if (Test-Path $jbr) { $env:JAVA_HOME = $jbr }
}
$aapt2 = Resolve-Tool -ExeName "aapt2" -CandidatePaths @(
    "$androidSdk\build-tools\*\aapt2.exe"
)
$apksigner = Resolve-Tool -ExeName "apksigner" -CandidatePaths @(
    "$androidSdk\build-tools\*\apksigner.bat"
)
$adb = Resolve-Tool -ExeName "adb" -CandidatePaths @(
    "$androidSdk\platform-tools\adb.exe"
)

if ($Aab) {
    $Release = $true
}

$buildsRoot = Join-Path $ProjectRoot "builds"
New-Item -ItemType Directory -Force -Path $buildsRoot | Out-Null
$gdIgnorePath = Join-Path $buildsRoot ".gdignore"
if (-not (Test-Path $gdIgnorePath)) {
    Set-Content -Path $gdIgnorePath -Value ""
}
$buildsDir = Join-Path $buildsRoot "android"
New-Item -ItemType Directory -Force -Path $buildsDir | Out-Null

$presetName = "Android"
$artifactName = if ($Release) { "estante-de-jogos-release.apk" } else { "estante-de-jogos-debug.apk" }
if ($Aab) {
    $presetName = "Android AAB"
    $artifactName = "estante-de-jogos.aab"
} elseif ($Arm64) {
    $presetName = "Android Arm64"
    $artifactName = if ($Release) { "estante-de-jogos-arm64-release.apk" } else { "estante-de-jogos-arm64-debug.apk" }
}

$outPath = Join-Path $buildsDir $artifactName
$exportFlag = if ($Release) { "--export-release" } else { "--export-debug" }

if (Test-Path $outPath) {
    Remove-Item $outPath -Force
}

$leanTemplate = Join-Path $ProjectRoot "builds\engine\android_release.apk"
$presetsFile = Join-Path $ProjectRoot "export_presets.cfg"
$presetsBackup = $null
$usingLeanTemplate = $false

try {
    $needsTempPresets = $false
    $presetsText = [IO.File]::ReadAllText($presetsFile, [Text.Encoding]::UTF8)

    if ($Release -and -not $Aab -and -not $StockTemplate -and (Test-Path $leanTemplate)) {
        $presetsText = $presetsText.Replace(
            'custom_template/release=""',
            'custom_template/release="res://builds/engine/android_release.apk"'
        )
        $usingLeanTemplate = $true
        $needsTempPresets = $true
        Write-Host "==> Usando template enxuto: builds\engine\android_release.apk" -ForegroundColor Green
    }

    if ($Aab) {
        $gradleBaseDir = Join-Path $buildsRoot "android_gradle"
        $gradleDir = Join-Path $gradleBaseDir "build"
        $buildVersionPath = Join-Path $gradleBaseDir ".build_version"
        if (-not (Test-Path (Join-Path $gradleDir "build.gradle"))) {
            $templateSourceZip = Join-Path $env:APPDATA "Godot\export_templates\4.7.2.stable\android_source.zip"
            if (-not (Test-Path $templateSourceZip)) {
                throw "android_source.zip não encontrado em $templateSourceZip"
            }
            Write-Host "==> Preparando projeto Gradle em builds\android_gradle\build..." -ForegroundColor Cyan
            Add-Type -AssemblyName System.IO.Compression.FileSystem
            if (Test-Path $gradleDir) { Remove-Item $gradleDir -Recurse -Force }
            New-Item -ItemType Directory -Force -Path $gradleBaseDir | Out-Null
            [IO.Compression.ZipFile]::ExtractToDirectory($templateSourceZip, $gradleDir)
        }
        if (-not (Test-Path $buildVersionPath)) {
            [IO.File]::WriteAllText($buildVersionPath, "4.7.2.stable", (New-Object Text.UTF8Encoding $false))
        }
        $leanAar = Join-Path $ProjectRoot "builds\engine\godot-lib.template_release.aar"
        $targetAar = Join-Path $gradleDir "libs\release\godot-lib.template_release.aar"
        if (-not $StockTemplate -and (Test-Path $leanAar)) {
            Copy-Item $leanAar $targetAar -Force
            $usingLeanTemplate = $true
            Write-Host "==> Usando AAR enxuto no AAB: builds\engine\godot-lib.template_release.aar" -ForegroundColor Green
        }
        $presetsText = $presetsText.Replace(
            'gradle_build/gradle_build_directory=""',
            'gradle_build/gradle_build_directory="res://builds/android_gradle"'
        )
        $needsTempPresets = $true
    }

    if ($Release) {
        $ksPath = $env:ESTANTE_RELEASE_KEYSTORE
        $ksUser = $env:ESTANTE_RELEASE_KEYSTORE_USER
        $ksPass = $env:ESTANTE_RELEASE_KEYSTORE_PASS
        if (-not $ksPath -or -not (Test-Path $ksPath)) {
            $debugKs = Join-Path $env:APPDATA "Godot\keystores\debug.keystore"
            if (-not (Test-Path $debugKs)) {
                throw "Keystore de lançamento não encontrado. Defina ESTANTE_RELEASE_KEYSTORE ou crie debug.keystore."
            }
            $ksPath = $debugKs
            $ksUser = "androiddebugkey"
            $ksPass = "android"
            Write-Warning "Release assinado com debug.keystore local para testes (defina ESTANTE_RELEASE_KEYSTORE para distribuição pública)."
        } else {
            Write-Host "==> Assinando Release com ESTANTE_RELEASE_KEYSTORE..." -ForegroundColor Cyan
        }
        $ksEscaped = $ksPath.Replace("\", "/")
        $presetsText = $presetsText.Replace('keystore/release=""', "keystore/release=`"$ksEscaped`"")
        $presetsText = $presetsText.Replace('keystore/release_user=""', "keystore/release_user=`"$ksUser`"")
        $presetsText = $presetsText.Replace('keystore/release_password=""', "keystore/release_password=`"$ksPass`"")
        $needsTempPresets = $true
    }

    if ($needsTempPresets) {
        $presetsBackup = [IO.File]::ReadAllBytes($presetsFile)
        [IO.File]::WriteAllText($presetsFile, $presetsText, (New-Object Text.UTF8Encoding $false))
    }

    Write-Host "==> 1/4 Atualizando recursos importados no Godot 4..." -ForegroundColor Cyan
    & $godotConsole --headless --path $ProjectRoot --import --quit
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

    Write-Host "==> 2/4 Exportando '$presetName' ($exportFlag)..." -ForegroundColor Cyan
    $prevPref = $ErrorActionPreference
    $ErrorActionPreference = "Continue"
    $exportOutput = & $godotConsole --headless --path $ProjectRoot $exportFlag $presetName $outPath 2>&1 | ForEach-Object { $_.ToString() }
    $exportExit = $LASTEXITCODE
    $ErrorActionPreference = $prevPref
    $exportOutput | ForEach-Object { Write-Host $_ }
    if ($exportExit -ne 0) { exit $exportExit }
} finally {
    if ($null -ne $presetsBackup) {
        [IO.File]::WriteAllBytes($presetsFile, $presetsBackup)
    }
}

if (-not (Test-Path $outPath) -or (Get-Item $outPath).Length -le 0) {
    Write-Error "Artefato não foi gerado ou está vazio: $outPath"
    exit 1
}

if ($Aab) {
    $aabSizeMb = [math]::Round((Get-Item $outPath).Length / 1MB, 2)
    Write-Host "==> 3/4 Bundle AAB gerado para Play Store: $outPath ($aabSizeMb MB)" -ForegroundColor Green
    Write-Host "==> 4/4 Instalação direta omitida (AAB é para envio à Play Store)." -ForegroundColor DarkGray
    exit 0
}

if ($Release) {
    $prevPref = $ErrorActionPreference
    $ErrorActionPreference = "Continue"
    & $apksigner verify $outPath 2>&1 | Out-Null
    $verifyExit = $LASTEXITCODE
    $ErrorActionPreference = $prevPref

    if ($verifyExit -ne 0) {
        $ksPath = $env:ESTANTE_RELEASE_KEYSTORE
        $ksPass = $env:ESTANTE_RELEASE_KEYSTORE_PASS
        $ksAlias = $env:ESTANTE_RELEASE_KEYSTORE_ALIAS
        if ($ksPath -and (Test-Path $ksPath)) {
            Write-Host "==> Assinando APK Release com ESTANTE_RELEASE_KEYSTORE..." -ForegroundColor Cyan
            $signArgs = @("sign", "--ks", $ksPath)
            if ($ksAlias) { $signArgs += @("--ks-key-alias", $ksAlias) }
            if ($ksPass) { $signArgs += @("--ks-pass", "pass:$ksPass") }
            $signArgs += $outPath
            & $apksigner @signArgs
            if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
        } else {
            $debugKs = Join-Path $env:APPDATA "Godot\keystores\debug.keystore"
            if (-not (Test-Path $debugKs)) {
                throw "APK Release não assinado e nenhum keystore encontrado. Defina ESTANTE_RELEASE_KEYSTORE ou crie debug.keystore."
            }
            Write-Warning "APK Release assinado com debug.keystore local para testes (defina ESTANTE_RELEASE_KEYSTORE para distribuição pública)."
            & $apksigner sign --ks $debugKs --ks-key-alias androiddebugkey --ks-pass pass:android $outPath
            if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
        }
    }
}

Write-Host "==> 3/4 Auditando APK com aapt2 (Mínima Permissão & Portrait)..." -ForegroundColor Cyan
$badging = & $aapt2 dump badging $outPath
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
$badging | Select-String -Pattern "^(package:|application-label:|native-code:)" | ForEach-Object { Write-Host $_.Line }

$permLines = & $aapt2 dump permissions $outPath
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
$permLines | ForEach-Object { Write-Host $_ }

$usesPerms = @()
foreach ($line in $permLines) {
    if ($line -match "uses-permission:\s*name='([^']+)'") {
        $usesPerms += $Matches[1]
    }
}

if ($Release) {
    if ($usesPerms.Count -gt 0) {
        Write-Error ("Violação do Princípio de Mínima Permissão em Release! Permissões encontradas: " + ($usesPerms -join ", "))
        exit 1
    }
    Write-Host "OK: 0 permissões no APK Release." -ForegroundColor Green
} else {
    $unexpected = $usesPerms | Where-Object { $_ -ne "android.permission.INTERNET" }
    if ($unexpected.Count -gt 0) {
        Write-Error ("Permissões inesperadas no APK Debug: " + ($unexpected -join ", "))
        exit 1
    }
    if ($usesPerms -contains "android.permission.INTERNET") {
        Write-Host "AVISO (esperado em Debug): template android_debug.apk do Godot injeta INTERNET para debugger remoto; em Release é 0 permissões." -ForegroundColor Yellow
    } else {
        Write-Host "OK: 0 permissões no APK Debug." -ForegroundColor Green
    }
}

$manifestTree = & $aapt2 dump xmltree $outPath --file AndroidManifest.xml
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
$portraitMatch = $manifestTree | Select-String -Pattern "screenOrientation.*=(?:0x)?1\b"
if (-not $portraitMatch) {
    Write-Error "screenOrientation Portrait (1) não encontrado no AndroidManifest.xml!"
    exit 1
}
Write-Host "OK: Orientação travada em Portrait (screenOrientation=1) confirmada." -ForegroundColor Green

$apkSizeMb = [math]::Round((Get-Item $outPath).Length / 1MB, 2)
$templateTag = if ($usingLeanTemplate) { "template enxuto" } else { "template padrão" }
Write-Host "APK validado ($templateTag): $outPath ($apkSizeMb MB)" -ForegroundColor Green

if ($Install) {
    Write-Host "==> 4/4 Instalando no dispositivo via adb..." -ForegroundColor Cyan
    $devicesOut = & $adb devices
    $online = $devicesOut | Select-String -Pattern "\tdevice$"
    if (-not $online) {
        Write-Warning "Nenhum dispositivo Android conectado com Depuração USB ativa."
        Write-Host "Conecte o aparelho via USB, ative a Depuração USB e execute: .\tools\build_android.ps1 -Install"
        exit 0
    }
    & $adb install -r $outPath
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
    & $adb shell am start -n "com.juliangn.estantedejogos/com.godot.game.GodotApp"
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
    Write-Host "App instalado e iniciado no dispositivo!" -ForegroundColor Green
} else {
    Write-Host "==> 4/4 Instalação via adb omitida (use -Install para instalar no aparelho conectado)." -ForegroundColor DarkGray
}
