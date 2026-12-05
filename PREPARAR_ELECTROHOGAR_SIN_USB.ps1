# ElectroHogar - instalar y conectar Android SIN CABLE USB (Windows + XAMPP).
# Requisitos: Flutter + Android SDK instalados; Apache/MySQL encendidos;
# el celular y el PC conectados a la misma Wi-Fi privada.
# Esta herramienta genera un APK, lo publica SOLO en el Apache local y
# muestra la URL desde la cual el Samsung puede instalarlo sin usar ADB.
param([switch]$NoCompilar)

$ErrorActionPreference = "Stop"
$raiz = $PSScriptRoot
$app = Join-Path $raiz "flutter_app"
$carpetaPublica = Join-Path $raiz "instalar"
$apkPublico = Join-Path $carpetaPublica "ElectroHogar.apk"
$nombreProyecto = Split-Path $raiz -Leaf

if (!(Test-Path (Join-Path $app "pubspec.yaml"))) {
    throw "No se encontro flutter_app en $raiz. Guarda este script en la raiz de ElectroHogar."
}

Write-Host ""
Write-Host "============================================" -ForegroundColor Red
Write-Host " ELECTROHOGAR - INSTALACION SIN USB" -ForegroundColor White
Write-Host "============================================" -ForegroundColor Red
Write-Host "Asegurate de encender Apache y MySQL en XAMPP." -ForegroundColor Yellow

# Elegir IP IPv4 de una interfaz conectada. Priorizar Wi-Fi, si existe.
$configs = @(Get-NetIPConfiguration | Where-Object {
    $_.IPv4Address -and $_.IPv4DefaultGateway -and
    $_.NetAdapter -and $_.NetAdapter.Status -eq "Up"
})
$candidatos = @()
foreach ($red in $configs) {
    foreach ($addr in @($red.IPv4Address)) {
        $valor = $addr.IPAddress
        if (!$valor -or $valor -match '^(127\.|169\.254\.)') { continue }
        $preferida = $red.InterfaceAlias -match 'Wi-?Fi|WLAN|Inal.mbric|Wireless' -or
          $red.NetAdapter.InterfaceDescription -match 'Wi-?Fi|WLAN|Wireless|802.11'
        $candidatos += [pscustomobject]@{
            IP = $valor
            Adaptador = $red.InterfaceAlias
            WiFi = [bool]$preferida
            InterfaceIndex = $red.InterfaceIndex
        }
    }
}
$candidatos = @($candidatos | Sort-Object -Property @{Expression='WiFi';Descending=$true}, IP -Unique)
if ($candidatos.Count -eq 0) {
    throw "No se encontro una IP local con acceso de red. Conecta tu laptop al Wi-Fi y ejecuta de nuevo."
}
if ($candidatos.Count -eq 1) {
    $elegida = $candidatos[0]
} else {
    Write-Host "Estas son las redes de tu laptop:"
    for ($i=0; $i -lt $candidatos.Count; $i++) {
        Write-Host ("{0}) {1} - {2}" -f ($i+1),$candidatos[$i].IP,$candidatos[$i].Adaptador)
    }
    $eleccion = Read-Host "Numero de la red que usa tu Samsung (Enter = 1)"
    if ([string]::IsNullOrWhiteSpace($eleccion)) { $eleccion = "1" }
    $indice = 0
    if (![int]::TryParse($eleccion,[ref]$indice) -or
        $indice -lt 1 -or $indice -gt $candidatos.Count) {
        throw "Numero de red invalido."
    }
    $elegida = $candidatos[$indice-1]
}
$ip = $elegida.IP
$apiUrl = "http://$ip/$nombreProyecto/api"
$instalarUrl = "http://$ip/$nombreProyecto/instalar/"
Write-Host ("IP detectada: " + $ip) -ForegroundColor Green

try {
    $perfil = Get-NetConnectionProfile -InterfaceIndex $elegida.InterfaceIndex -ErrorAction Stop
    if ($perfil.NetworkCategory -eq "Public") {
        Write-Warning "Tu conexion Windows esta marcada Publica. Para compartir XAMPP usa solo Wi-Fi privada de confianza."
    }
} catch {}

if (!(Test-NetConnection -ComputerName "127.0.0.1" -Port 80 -InformationLevel Quiet -WarningAction SilentlyContinue)) {
    throw "Apache no responde en el puerto 80. Enciende Apache en XAMPP antes de continuar."
}

if (!$NoCompilar) {
    $cmd = Get-Command flutter -ErrorAction SilentlyContinue
    if (!$cmd) { throw "No se encontro Flutter en PowerShell. Abre la consola donde ya usas flutter run." }
    $flutter = $cmd.Source
    Push-Location $app
    try {
        if (!(Test-Path "android/app/src/main/AndroidManifest.xml")) {
            Write-Host "Creando archivos Android..." -ForegroundColor Cyan
            & $flutter create . --platforms=android --org com.electrohogar --project-name electrohogar_mobile
            if ($LASTEXITCODE -ne 0) { throw "No se pudo preparar Android." }
        }
        # Android permite HTTP solamente para la demostracion dentro de la Wi-Fi.
        Copy-Item "config/AndroidManifest.xml" "android/app/src/main/AndroidManifest.xml" -Force
        Write-Host "Preparando Flutter..." -ForegroundColor Cyan
        & $flutter pub get
        if ($LASTEXITCODE -ne 0) { throw "Fallo flutter pub get." }
        Write-Host "Creando APK para la red: $apiUrl" -ForegroundColor Cyan
        & $flutter build apk --release "--dart-define=API_URL=$apiUrl"
        if ($LASTEXITCODE -ne 0) {
            throw "La compilacion del APK fallo. Revisa el error mostrado arriba."
        }
        $origen = Join-Path $app "build/app/outputs/flutter-apk/app-release.apk"
        if (!(Test-Path $origen)) { throw "No se genero app-release.apk." }
        New-Item -ItemType Directory -Path $carpetaPublica -Force | Out-Null
        Copy-Item $origen $apkPublico -Force
    } finally {
        Pop-Location
    }
} elseif (!(Test-Path $apkPublico)) {
    throw "No existe instalar/ElectroHogar.apk. Ejecuta sin -NoCompilar para generar la aplicacion."
}

# Pagina de instalacion accesible desde el navegador del telefono en la Wi-Fi.
$pagina = @'
<!doctype html>
<html lang="es">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Instalar ElectroHogar</title>
<style>
*{box-sizing:border-box}body{font-family:Arial,Helvetica,sans-serif;background:#111216;color:#fff;margin:0;padding:30px 18px}
main{max-width:460px;margin:30px auto;padding:32px 24px;background:#202126;border-radius:20px}
h1{font-size:30px;margin:8px 0 12px}p{color:#d6d7db;line-height:1.6}
a.btn{display:block;padding:18px 10px;text-align:center;background:#dc2626;color:white;font-weight:bold;text-decoration:none;border-radius:12px;margin:25px 0}
small{color:#aeb0b7}strong{color:#fff}
</style>
</head><body><main>
<h1>ElectroHogar</h1>
<p>Instala la aplicacion en tu Samsung directamente por Wi-Fi, sin conectar el cable USB.</p>
<a class="btn" href="./ElectroHogar.apk" download>DESCARGAR APK</a>
<p>Abre el archivo descargado en el telefono y acepta instalarlo si confias en este proyecto.</p>
<p><strong>Despues, abre ElectroHogar e inicia sesion.</strong></p>
<small>Debe mantenerse encendido el servidor Apache y MySQL en la laptop, con ambos dispositivos en la misma red privada.</small>
</main></body></html>
'@
New-Item -ItemType Directory -Path $carpetaPublica -Force | Out-Null
Set-Content -Path (Join-Path $carpetaPublica "index.html") -Value $pagina -Encoding UTF8

Write-Host ""
Write-Host "LISTO: El APK esta publicado en XAMPP." -ForegroundColor Green
Write-Host ""
Write-Host "1) Samsung y laptop: misma Wi-Fi."
Write-Host "2) En Chrome del Samsung abre ESTA DIRECCION:" -ForegroundColor Yellow
Write-Host "   $instalarUrl" -ForegroundColor Green
Write-Host "3) Pulsa DESCARGAR APK, instalalo y abre ElectroHogar."
Write-Host "4) Si la app pide 'Servidor PHP', escribe:" -ForegroundColor Yellow
Write-Host "   $apiUrl" -ForegroundColor Green
Write-Host ""
Write-Host "Si el celular no abre el enlace, revisa Firewall de Windows y que Wi-Fi sea privada." -ForegroundColor Yellow
Write-Host "NO necesitas ADB, USB ni flutter run para usar la app instalada." -ForegroundColor Green
Write-Host "La laptop/XAMPP debe seguir encendida; para uso por Internet hace falta hosting HTTPS."
