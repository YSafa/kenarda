# Yayin surumunu derler ve telefondakinin USTUNE kurar. Notlar silinmez.
# "flutter install" kullanma: eski surumu once silebilir.
param([string]$YapiNo)
$ErrorActionPreference = 'Stop'
$ek = if ($YapiNo) { "--build-number=$YapiNo" }
flutter build apk --release $ek
if ($LASTEXITCODE -ne 0) { exit 1 }
& "$env:LOCALAPPDATA\Android\Sdk\platform-tools\adb.exe" -d install -r "$PSScriptRoot\..\build\app\outputs\flutter-apk\app-release.apk"
exit $LASTEXITCODE
