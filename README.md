# Dual-boot Windows 11 + Ubuntu — automatización para 16 PCs de laboratorio

Este kit automatiza: meter la USB, prender el PC, y que solo (sin tocar
teclado ni mouse) quede con **Windows 11 en la primera mitad del disco y
Ubuntu 26.04.1 en la segunda mitad**, en modo dual-boot real (menú GRUB con
las dos opciones).

La misma USB de 128GB queda partida en dos:
- **~64GB**: memoria Ventoy con las dos ISOs + los archivos de instalación
  desatendida (esta es la que usas para instalar en las 16 PCs).
- **~64GB**: partición exFAT llamada `XBOXGAMES`, libre para tus juegos.

> Recomendación (la que tú mismo elegiste): prueba TODO esto en **1 sola PC**
> antes de tocar las otras 15. Abajo hay una sección específica para eso.

---

## 0. Qué necesitas antes de empezar

- Las dos ISOs: `win11.iso` y una ISO de **Ubuntu 26.04.1 LTS Desktop**
  (`ubuntu-26.04.1-desktop-amd64.iso` — si descargas otra versión, cambia el
  nombre del archivo en `ventoy/ventoy.json`, en `flip-to-linux.ps1` y al
  copiar el archivo a la USB).
- La USB de 128GB.
- Una PC o laptop (Windows o Linux) para **armar** la USB (no tiene que ser
  una de las 16 del laboratorio).
- Las 16 PCs con el **orden de arranque de la BIOS/UEFI puesto en "USB
  primero"** (ver sección 3). Como son del mismo modelo de motherboard, esto
  se hace una vez y debería verse igual en las 16.

## 1. Supuestos que hice (ajústalos si no aplican)

- **Windows 11**, sin clave de producto (se activa después), cuenta local
  `labsistemas` / contraseña `<TU_CONTRASEÑA>` (en
  `windows/autounattend.xml`).
- **Ubuntu 26.04.1 LTS Desktop**, mismo usuario `labsistemas` / contraseña
  `<TU_CONTRASEÑA>` (debes generar el hash con `openssl passwd -6` y pegarlo en
  `ubuntu/autoinstall/user-data` con `openssl passwd -6`), teclado `latam`,
  idioma `es_CO.UTF-8`.
- Cada PC tiene **un solo disco interno** (no RAID, no varios discos). El
  script se detiene solo (no adivina) si detecta más de un disco fijo en una
  PC, precisamente porque dijiste que el almacenamiento varía entre máquinas.
- Se necesitan **mínimo ~60GB de disco** para que la mitad de cada SO tenga
  sentido. Si alguna PC quedó con un disco más chico que eso, el script para
  esa PC se aborta solo (revisa `C:\flip-to-linux.log` en Windows o
  `/var/log/lab-autoinstall.log` dentro del instalador de Ubuntu).
- No se crea partición de recuperación de Windows (para simplificar el
  reparto de espacio). Si la necesitas, dímelo y lo ajustamos.

## 2. Cómo funciona el "encadenado" automático (para que entiendas qué esperar)

1. Metes la USB, prendes el PC → arranca Ventoy → **arranca Windows 11 solo**
   (autounattend.xml), usando el disco completo temporalmente.
2. Al terminar, en el primer login automático corre
   `flip-to-linux.ps1`, que:
   - **encoge** la partición de Windows al 50% del disco (deja la otra mitad
     libre, sin tocar);
   - le dice a Ventoy (editando `ventoy.json` en la misma USB) que la
     próxima vez arranque **Ubuntu** en vez de Windows;
   - reinicia.
3. Como la BIOS tiene USB primero, arranca Ventoy de nuevo → esta vez
   **arranca el instalador de Ubuntu solo** (autoinstall), que:
   - detecta el disco y la partición EFI que Windows ya dejó;
   - instala Ubuntu en el espacio libre (la otra mitad);
   - reutiliza esa misma partición EFI (no se pisan);
   - activa `os-prober` para que GRUB detecte Windows automáticamente.
4. Ubuntu deja GRUB instalado con las dos opciones (Windows / Ubuntu). En
   este punto **ya puedes sacar la USB** — GRUB queda como el que manda al
   prender el PC normalmente.

Todo el proceso, de principio a fin, no necesita que nadie toque el teclado
— salvo la única cosa que no se puede automatizar por software: dejar la
BIOS en "USB primero" una vez por PC (sección 3).

## 3. Configuración de BIOS (una vez por PC, antes de la primera prueba)

Entra al BIOS/UEFI (tecla típica: Del, F2 o F12 al prender) y pon el
**disco USB como primer dispositivo de arranque**, por encima del disco
interno. Como las 16 PCs comparten motherboard, el menú debería ser
idéntico en todas. Dos formas de hacerlo:

- **Manual**, una vez por PC (más simple, recomendado para empezar).
- Si el fabricante de la motherboard tiene una herramienta de línea de
  comandos para exportar/importar configuración de BIOS en lote, dime la
  marca/modelo exacto y te ayudo a scriptear también ese paso.

## 4. Armar la USB

**Desde Linux:**
```bash
sudo ./build-usb/build_usb_linux.sh /dev/sdX /ruta/win11.iso /ruta/ubuntu-26.04.1-desktop-amd64.iso
```

**Desde Windows** (PowerShell como administrador, con Ventoy para Windows ya
descargado y descomprimido):
```powershell
Get-Disk | Format-Table Number,FriendlyName,Size,BusType   # para saber el numero de disco de tu USB
.\build-usb\build_usb_windows.ps1 -PhyDrive 1 -WinIso C:\isos\win11.iso -UbuntuIso C:\isos\ubuntu-26.04.1-desktop-amd64.iso -VentoyDir C:\ventoy
```

Ambos scripts **preguntan confirmación** antes de borrar la USB.

## 5. Probar en la PC #1 (antes de tocar las otras 15)

1. Pon el BIOS de esa PC en "USB primero" (sección 3).
2. Mete la USB, préndela, y **no toques nada**.
3. Deja correr Windows (instala solo, reinicia solo).
4. Cuando reinicie y arranque el instalador de Ubuntu, tampoco toques nada.
5. Al final deberías ver el menú de GRUB con Windows y Ubuntu.

Qué revisar si algo se detiene o falla:

| Dónde falla | Qué mirar |
|---|---|
| Windows no arranca / no bypasea TPM | Confirma que el disco tenga ≥60GB y revisa el BIOS (algunos requieren Secure Boot en modo "Setup Mode" o AHCI en vez de RAID) |
| `flip-to-linux.ps1` no encuentra la USB | La etiqueta de la USB debe ser exactamente `Ventoy` (la pone Ventoy por defecto). Revisa `C:\flip-to-linux.log` |
| No reinicia hacia Ubuntu | Verifica que el BIOS realmente quedó en "USB primero" (no solo para el primer arranque) |
| El instalador de Ubuntu se detiene en early-commands | Antes de que reinicie, presiona `Ctrl+Alt+F2` para una shell y revisa `/var/log/lab-autoinstall.log` y `/lab-disk-info.json`. Esta es la parte más "artesanal" de todo el kit — ver nota abajo. |
| GRUB no muestra Windows | Desde Ubuntu ya instalado: `sudo os-prober` y luego `sudo update-grub` |
| `autoinstall config did not create needed bootloader partition` | Ya corregido (v5): además del `"flag": "boot"` + `"grub_device": true` (fix v4), la partición EFI reutilizada de Windows necesita su propio `"format"` con `"preserve": true` — un `mount` debe apuntar al `id` de un `format`, nunca al `id` de la partición directamente (así lo documenta curtin). Si vuelve a salir, revisa `early-commands` en `ubuntu/autoinstall/user-data`. |
| El instalador de Ubuntu se congela por completo en "Try or Install Ubuntu" (no reacciona a nada, ni al teclado) | **Causa real confirmada en este proyecto: el puerto USB.** En una de las PCs de prueba, la USB Ventoy conectada a un puerto USB 3.0 específico hacía que el arranque en vivo de Ubuntu se congelara por completo; cambiándola a otro puerto USB se solucionó al instante. Si te pasa esto, **lo primero es probar otro puerto USB** (idealmente uno 2.0) antes de sospechar de la configuración. Nota aparte: durante el diagnóstico también encontramos un [issue abierto en GitHub de Ventoy (#3584)](https://github.com/ventoy/Ventoy/issues/3584) sobre incompatibilidad entre Ventoy y el instalador nuevo (basado en Snap) de Ubuntu 26.04 en algunos equipos — no resultó ser la causa en nuestro caso, pero si cambiar de puerto no soluciona el congelamiento, vale la pena tenerlo en cuenta y probar con Ubuntu 24.04.x LTS como alternativa. |

> **Nota honesta sobre el paso más delicado:** la parte que reescribe la
> configuración de disco de Ubuntu (`early-commands` en
> `ubuntu/autoinstall/user-data`) está armada según la documentación oficial
> de Canonical y ejemplos reales de otros que hicieron algo parecido, pero
> es la pieza con más probabilidad de necesitar un ajuste fino según el
> hardware exacto de tus PCs — por eso probamos en 1 sola primero. Si falla,
> mándame el contenido de `/var/log/lab-autoinstall.log` de esa PC y lo
> corregimos.

## 6. Una vez que la PC #1 funcionó: las otras 15

Repite exactamente lo mismo: BIOS en "USB primero", mete la misma USB,
prende, espera. Puedes ir de PC en PC dejando cada una arrancando mientras
preparas la siguiente — no necesitas quedarte parado frente a ninguna.

Al terminar cada PC (cuando veas el menú de GRUB), saca la USB antes de
llevarla a la siguiente máquina.

## 7. Después: activar Windows

Ninguna de las 16 quedó con clave de Windows. Actívalas cuando tengas las
claves, desde Configuración → Sistema → Activación, o en bloque con tu
herramienta de gestión de licencias (KMS/volumen) si tienes una — avísame
si quieres que dejemos ya el campo listo en `autounattend.xml` para cuando
tengas las claves.

## 8. Estructura de este kit

```
dualboot-lab-toolkit/
├── README.md                          (este archivo)
├── build-usb/
│   ├── build_usb_linux.sh             (arma la USB desde Linux)
│   └── build_usb_windows.ps1          (arma la USB desde Windows)
├── ventoy/
│   └── ventoy.json                    (menú/autoinstall de Ventoy, etapa 1 = Windows)
├── windows/
│   ├── autounattend.xml               (instala Windows 11 sin intervención)
│   └── post-install/
│       └── flip-to-linux.ps1          (encoge la partición y activa la etapa 2)
└── ubuntu/
    └── autoinstall/
        ├── user-data                  (instala Ubuntu en la mitad libre, autoinstall)
        └── meta-data                  (vacío, lo exige cloud-init)
```

## 9. Fuentes que usé para armar esto

- [Ventoy — Disk Layout (GPT), espacio reservado](https://www.ventoy.net/en/doc_disk_layout_gpt.html)
- [Ventoy — Plugin auto_install](https://www.ventoy.net/en/plugin_autoinstall.html)
- [Ventoy — Plugin control (arranque por defecto sin tocar teclado)](https://www.ventoy.net/en/plugin_control.html)
- [Ventoy — línea de comandos en Windows (VTOYCLI, /R:)](https://www.ventoy.net/en/doc_windows_cli.html)
- [Automatizar tamaño de particiones en Windows 11 (autounattend.xml + diskpart dinámico)](https://blog.lenovocdrt.com/automate-partition-sizes-when-using-windows-11-iso/)
- [Canonical — referencia oficial de autoinstall (early-commands, storage, /autoinstall.yaml)](https://canonical-subiquity.readthedocs-hosted.com/en/latest/reference/autoinstall-reference.html)
- [Partición dinámica en autoinstall de Ubuntu (early-commands reescribiendo storage config)](https://yayimorphology.org/ubuntu-server-unattended-installation-with-dynamic-partitioning-deep-dive.html)
- [Referencia de storage-config de curtin/subiquity (preserve, size: -1, grub_device)](https://github.com/cominotti/ubuntu-autoinstall/blob/main/references/storage-config.md)
- [Autoinstall en Ubuntu Desktop 24.04 LTS](https://blog.local-optimum.net/getting-started-with-autoinstall-on-ubuntu-desktop-24-04-lts-147a1defb2de)
- [Curtin — Storage (clave `flag: boot` para marcar la partición ESP en tablas GPT)](https://curtin.readthedocs.io/en/latest/topics/storage.html)
