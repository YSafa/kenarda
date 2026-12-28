# Kenarda'nın kalıcı imza anahtarını bir kez oluşturur.
# Anahtar ve parola proje klasörünün DIŞINDA durur: %USERPROFILE%\Kenarda-imza
$ErrorActionPreference = 'Stop'
$klasor = Join-Path $env:USERPROFILE 'Kenarda-imza'
$jks = Join-Path $klasor 'kenarda.jks'
$ayar = Join-Path $klasor 'imza.properties'
$keytool = 'C:\Program Files\Android\Android Studio\jbr\bin\keytool.exe'

if (Test-Path $jks) { Write-Host "Anahtar zaten var, dokunulmadı: $jks"; return }
if (-not (Test-Path $keytool)) { Write-Host "keytool bulunamadı: $keytool"; return }

function Read-Parola($soru) {
  $gizli = Read-Host $soru -AsSecureString
  $adres = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($gizli)
  try { [Runtime.InteropServices.Marshal]::PtrToStringBSTR($adres) }
  finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($adres) }
}

while ($true) {
  $parola = Read-Parola 'Yeni imza parolası (yazarken görünmez)'
  if ($parola.Length -lt 6) { Write-Host 'En az 6 karakter olmalı.'; continue }
  if ($parola -notmatch '^[\x21-\x7E]+$') { Write-Host 'Türkçe harf veya boşluk kullanma.'; continue }
  if ($parola -cne (Read-Parola 'Aynı parolayı tekrar yaz')) { Write-Host 'İkisi aynı değil, baştan.'; continue }
  break
}

New-Item -ItemType Directory -Force $klasor | Out-Null
$env:KENARDA_PAROLA = $parola
try {
  & $keytool -genkeypair -keystore $jks -storetype PKCS12 -alias kenarda -keyalg RSA -keysize 4096 `
    -validity 36500 -dname 'CN=Kenarda' '-storepass:env' KENARDA_PAROLA
  if ($LASTEXITCODE -ne 0 -or -not (Test-Path $jks)) { Write-Host 'Anahtar oluşturulamadı.'; return }
  # .properties biçiminde ters eğik çizgi kaçırılmalı.
  $satirlar = @(
    'storeFile=' + $jks.Replace('\', '/')
    'keyAlias=kenarda'
    'parola=' + $parola.Replace('\', '\\')
  )
  [IO.File]::WriteAllLines($ayar, $satirlar, (New-Object Text.UTF8Encoding $false))
  & $keytool -exportcert -keystore $jks -alias kenarda -file (Join-Path $klasor 'kenarda-sertifika.cer') '-storepass:env' KENARDA_PAROLA
}
finally {
  Remove-Item Env:\KENARDA_PAROLA -ErrorAction SilentlyContinue
  $parola = $null
}
Write-Host ''
Write-Host "Tamam. Anahtar: $jks"
Write-Host 'Şimdi kenarda.jks dosyasını Drive veya USB''ye kopyala, parolayı şifre yöneticine yaz.'
