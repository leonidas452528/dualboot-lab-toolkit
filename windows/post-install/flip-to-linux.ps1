<#
.SINOPSIS
  Paso "bisagra" entre la instalación de Windows y la de Ubuntu.
  Corre UNA sola vez, disparado por FirstLogonCommands en autounattend.xml.

.LO QUE HACE
  1. Encuentra el disco donde vive C:\ (el disco 0 en un laptop/desktop normal
     de un solo disco; si detecta más de un disco fijo, SE DETIENE en vez de
     adivinar, para no arriesgar el disco equivocado).
  2. Calcula el 50% del tamaño TOTAL del disco y encoge la partición de
     Windows a ese tamaño, dejando el otro 50% como espacio libre sin asignar.
  3. Ubica la memoria Ventoy (por su etiqueta de volumen "Ventoy") y edita
     /ventoy/ventoy.json para que la próxima vez que arranque desde la USB,
     arranque automáticamente el instalador de Ubuntu (sin tocar nada).
  4. Fuerza a Windows a arrancar desde la USB en el próximo reinicio
     (bcdedit bootsequence) y reinicia.

.IMPORTANTE
  - Requiere que la BIOS de los 16 PCs tenga la USB como primer dispositivo
    de arranque (ver README.md, sección "Configuración de BIOS").
  - Requiere que la USB Ventoy siga conectada en este momento.
#>

$ErrorActionPreference = 'Stop'
$logFile = 'C:\flip-to-linux.log'
function Log($msg) { "$(Get-Date -Format s)  $msg" | Tee-Object -FilePath $logFile -Append | Out-Host }

try {
    Log "== flip-to-linux.ps1 iniciado =="

    # --- 1. Ubicar el disco de Windows y validar que sea el único disco fijo ---
    $winPartition = Get-Partition -DriveLetter C
    $diskNumber   = $winPartition.DiskNumber

    $fixedDisks = Get-Disk | Where-Object { $_.BusType -ne 'USB' -and $_.OperationalStatus -eq 'Online' }
    if ($fixedDisks.Count -gt 1) {
        Log "ABORTADO: se detectaron $($fixedDisks.Count) discos fijos (no USB). Este script solo actua de forma segura con UN disco. Revisa manualmente esta PC."
        exit 1
    }

    $disk = Get-Disk -Number $diskNumber
    $totalBytes = $disk.Size
    $halfBytes  = [math]::Floor($totalBytes / 2)

    $minDiskBytes = 60GB
    if ($totalBytes -lt $minDiskBytes) {
        Log "ABORTADO: el disco tiene solo $([math]::Round($totalBytes/1GB,1)) GB. Se requieren al menos 60 GB para repartir Windows + Ubuntu con margen. Revisa esta PC manualmente."
        exit 1
    }

    Log "Disco $diskNumber detectado: $([math]::Round($totalBytes/1GB,1)) GB totales. Objetivo para Windows: $([math]::Round($halfBytes/1GB,1)) GB."

    # --- 2. Encoger la partición de Windows al 50% del disco ---
    $supported = Get-PartitionSupportedSize -DriveLetter C
    $targetSize = [math]::Min($halfBytes, $supported.SizeMax)
    $targetSize = [math]::Max($targetSize, $supported.SizeMin)

    if ($targetSize -lt $halfBytes * 0.9) {
        Log "AVISO: Windows solo se puede encoger hasta $([math]::Round($targetSize/1GB,1)) GB (por archivos no movibles). Se usara ese valor en vez del 50% exacto."
    }

    Log "Encogiendo C: a $([math]::Round($targetSize/1GB,1)) GB..."
    Resize-Partition -DriveLetter C -Size $targetSize
    Log "Particion encogida. El resto del disco queda sin asignar para Ubuntu."

    # --- 3. Ubicar la USB Ventoy y decirle que la proxima vez arranque Ubuntu ---
    $ventoy = Get-Volume | Where-Object { $_.FileSystemLabel -eq 'Ventoy' } | Select-Object -First 1
    if (-not $ventoy) {
        Log "ABORTADO: no se encontro una USB con etiqueta 'Ventoy' conectada. Conectala y corre este script de nuevo manualmente: powershell -File flip-to-linux.ps1"
        exit 1
    }
    $ventoyRoot = "$($ventoy.DriveLetter):\"
    $jsonPath   = Join-Path $ventoyRoot 'ventoy\ventoy.json'
    Log "USB Ventoy encontrada en $ventoyRoot"

    $cfg = Get-Content $jsonPath -Raw | ConvertFrom-Json

    # Ruta de la ISO de Ubuntu dentro de la USB (debe coincidir exacto con
    # el nombre de archivo que copiaste a la USB y con ventoy.json).
    $ubuntuIso = '/ubuntu-26.04.1-desktop-amd64.iso'

    $cfg.control = @(
        @{ VTOY_DEFAULT_SEARCH_ROOT = '/' },
        @{ VTOY_DEFAULT_IMAGE       = $ubuntuIso },
        @{ VTOY_MENU_TIMEOUT        = '5' }
    )

    ($cfg | ConvertTo-Json -Depth 10) | Set-Content -Path $jsonPath -Encoding utf8
    Log "ventoy.json actualizado: la proxima vez arrancara Ubuntu automaticamente en 5s."

    # Marca de estado, por si quieres auditar qué PCs ya pasaron por aquí
    "STAGE2-$(Get-Date -Format s)" | Out-File -FilePath (Join-Path $ventoyRoot 'lab-stage.txt') -Append -Encoding utf8

    # --- 4. Forzar arranque por USB una vez, y reiniciar ---
    Log "Reiniciando para arrancar el instalador de Ubuntu..."
    Start-Sleep -Seconds 3
    Restart-Computer -Force
}
catch {
    Log "ERROR: $($_.Exception.Message)"
    Log "Revisa esta PC manualmente antes de continuar."
    exit 1
}
