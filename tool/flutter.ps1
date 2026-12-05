param([Parameter(ValueFromRemainingArguments=$true)][string[]]$FlutterArgs)
$ErrorActionPreference = 'Stop'
$projectRoot = Join-Path ([Environment]::GetFolderPath('UserProfile')) 'UniRemote'
if ($projectRoot -notlike 'C:\*' -or (Resolve-Path "$PSScriptRoot\..").Path -ne $projectRoot) { throw 'Run this helper from the UniRemote project under your C-drive user profile.' }
Set-Location -LiteralPath $projectRoot
$localTools = Join-Path $projectRoot '.tooling'
$env:Path = (@($env:Path -split ';' | Where-Object { $_ -match '^C:\\' }) -join ';')
$env:FLUTTER_ROOT = Join-Path $localTools 'flutter'
$env:PUB_CACHE = Join-Path $localTools 'pub'
$env:TEMP = $env:TMP = Join-Path $localTools 'temp'
$env:APPDATA = Join-Path $localTools 'config'
$env:LOCALAPPDATA = Join-Path $localTools 'local'
$env:FLUTTER_SUPPRESS_ANALYTICS = 'true'
$env:CI = 'true'
$env:DART_SUPPRESS_ANALYTICS = 'true'
$env:FLUTTER_ALREADY_LOCKED = $null
$env:GIT_TERMINAL_PROMPT = '0'
foreach ($dir in @($localTools,$env:PUB_CACHE,$env:TEMP,$env:APPDATA,$env:LOCALAPPDATA)) { [IO.Directory]::CreateDirectory($dir) | Out-Null }
if (!(Test-Path -LiteralPath "$env:FLUTTER_ROOT\bin\flutter.bat")) {
    git -c advice.detachedHead=false clone --depth 1 --branch 3.50.2 --single-branch https://github.com/flutter/flutter.git $env:FLUTTER_ROOT
    if ($LASTEXITCODE) { exit $LASTEXITCODE }
}
$env:Path = "$env:FLUTTER_ROOT\bin;$env:Path"
& "$env:FLUTTER_ROOT\bin\flutter.bat" --no-version-check --suppress-analytics @FlutterArgs
exit $LASTEXITCODE