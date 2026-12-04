# ClipFlow

[English](README.md) | **Español**

Gestor nativo de historial del portapapeles para macOS (macOS 14.0+ Sonoma / Sequoia y compatibilidad Liquid Glass en macOS 26+), construido con **Swift 6**, **SwiftUI**, **SwiftData** y **AppKit** (`LSUIElement = true`, sin icono en el Dock y 0,0 % de CPU en reposo).

## Características

- **Dos vistas instantáneas (`Tab`):**
  - **Vista Completa (`360 × 480 pt`):** Tarjetas apiladas con pestañas (*Historial*, *Fijados*, *Imágenes*, *Emojis*, *Símbolos*), menú contextual `•••`, protección con chincheta y *Borrar todo* con confirmación ligera (conserva los elementos fijados).
  - **Vista Compacta (`580 pt`):** Barra flotante centrada estilo Spotlight con foco inmediato en el buscador, hasta 6 filas de una línea y pegado instantáneo con `⌘1`–`⌘6`.
- **Pegado enriquecido o texto plano:** Conserva el formato RTF/HTML al pulsar `Enter` y lo elimina al pulsar `⌥ + Enter`.
- **Privacidad ante todo por diseño:**
  - Ignora automáticamente tipos confidenciales o transitorios del portapapeles y gestores de contraseñas (Apple Contraseñas, Acceso a Llaveros, 1Password, Bitwarden, KeePassXC, Proton Pass, Dashlane, Enpass y NordPass).
  - Ignora por defecto el Portapapeles Universal de macOS (`com.apple.is-remote-clipboard`) y las copias de archivos del Finder (`.fileURL`).
  - Retención configurable del historial (`24 horas`, `7 días`, `30 días`, `Siempre`) con purga automática al abrir o despertar del reposo y pausa rápida desde la barra de menú.
  - Actualizaciones verificadas criptográficamente (**Ed25519** con `CryptoKit`) y opción para funcionar 100 % sin conexión.

## Atajos de teclado

| Atajo | Acción |
| :--- | :--- |
| `⌥⌘V` | Abrir / cerrar ClipFlow (personalizable en Ajustes) |
| `Tab` | Alternar entre Vista Completa y Vista Compacta |
| `⌘F` | Enfocar el buscador |
| `⌘,` | Abrir Ajustes |
| `↑` / `↓` | Navegar entre elementos (y navegación 2D `←`/`→` en Emojis y Símbolos) |
| `Enter` | Pegar el elemento seleccionado (conserva formato RTF/HTML) |
| `⌥ + Enter` | Pegar como texto plano |
| `⌘1` – `⌘6` | Pegado instantáneo en Vista Compacta |
| `⌘ + ⌫` | Eliminar el elemento seleccionado |
| `Esc` | Limpiar búsqueda o cerrar el panel |

## Instalación

### Descarga directa (`.dmg` — Recomendada para la mayoría de usuarios)

1. Descarga [**ClipFlow.dmg**](https://github.com/Alexgmatosc/ClipFlow/releases/latest/download/ClipFlow.dmg) (checksum disponible en `ClipFlow.dmg.sha256`).
2. Abre el archivo `.dmg` y arrastra **ClipFlow.app** a la carpeta **Aplicaciones**.
3. Abre **ClipFlow** desde Aplicaciones (la primera vez, si macOS Gatekeeper avisa de desarrollador no identificado, haz clic derecho sobre `ClipFlow.app` → **Abrir**, o permítelo en *Ajustes del Sistema → Privacidad y seguridad*).

### Instalador en una línea (Terminal — sin Homebrew ni Xcode)

Verifica la integridad SHA-256 (y la firma Ed25519 si Swift CLT u OpenSSL 3 están disponibles) con reemplazo atómico y rollback antes de instalar en `/Applications/ClipFlow.app`:

```bash
curl -fsSL https://raw.githubusercontent.com/Alexgmatosc/ClipFlow/main/Scripts/install.sh | bash
```

### Homebrew Cask

```bash
brew tap alexgmatosc/clipflow
brew trust alexgmatosc/clipflow
brew install --cask clipflow
open /Applications/ClipFlow.app && open "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"
```

> **Tras instalar:** Activa **ClipFlow** en *Ajustes del Sistema → Privacidad y seguridad → Accesibilidad* para habilitar el pegado automático con `⌘V`.

### Desinstalar (Homebrew)

```bash
pkill -x ClipFlow || true
brew uninstall --cask --zap clipflow
```

## Privacidad y arquitectura local

- **Ubicación de los datos:** `~/Library/Application Support/ClipFlow/` (`ClipFlow.store` + `Images/`), creados con permisos POSIX `0700` (solo legibles por tu usuario de macOS).
- **Cero telemetría:** ClipFlow nunca envía datos del portapapeles ni analíticas a ningún servidor.
- **Comprobación de red opcional:** La única petición saliente es `GET https://api.github.com/repos/Alexgmatosc/ClipFlow/releases/latest` para buscar actualizaciones. Desactiva **Buscar actualizaciones automáticamente** en *Ajustes → General* para tener tráfico de red estrictamente cero.

## Sobre Gatekeeper de macOS y distribución Open Source

ClipFlow es una aplicación indie gratuita y de código abierto distribuida sin un certificado de pago Apple Developer ID (99 \$/año). Al estar firmada en modo *ad-hoc* en lugar de notarizada por Apple:

- Al instalar con **Homebrew** o **`Scripts/install.sh`**, el atributo de cuarentena de macOS se limpia automáticamente.
- Todas las versiones oficiales se compilan de forma reproducible con [GitHub Actions](.github/workflows/release.yml) y se firman con **Ed25519** (`ClipFlow.zip.sig` + `ClipFlow.zip.sha256`). Consulta [SECURITY.md](SECURITY.md) para ver los comandos de verificación.
- ¿Prefieres compilarla desde el código fuente? Solo necesitas dos comandos:

```bash
git clone https://github.com/Alexgmatosc/ClipFlow.git && cd ClipFlow
./Scripts/release.sh 0.8.3 --unsigned-dev && open dist/ClipFlow.app
```

## Licencia

Licencia MIT — consulta [LICENSE](LICENSE).
