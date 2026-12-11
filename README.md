# Pomodoro Glass (macOS)

Aplicación nativa para macOS (`macOS 14.0+`) construida con **Swift** y **SwiftUI** que vive en la barra superior (`MenuBarExtra`), combina un temporizador Pomodoro configurable con síntesis de audio en memoria (`AVFoundation`), notificaciones locales (`UNUserNotificationCenter`) y un bloqueador de dominios de doble capa (`/etc/hosts` + `pfctl`) gestionado por un servicio privilegiado en segundo plano vía XPC.

---

## Características implementadas

### 1. Interfaz "Glass" (`MenuBarExtra`)
- **Barra de menú:** ícono minimalista con cuenta regresiva en `monospacedDigit()` cuando hay una sesión activa.
- **Popover translúcido (`344px`):** construido con `NSVisualEffectView` (`.hudWindow`), tarjetas `.ultraThinMaterial`, esquinas continuas (`RoundedRectangle(..., style: .continuous)`) y bordes `Color.white.opacity(0.15)`.
- **Tres vistas principales:**
  - **Temporizador:** anillo de progreso circular animado, tiempo en `monospacedDigit()`, selector de fase (*Enfoque*, *Descanso corto*, *Descanso largo*), indicador de ciclos, controles de *Iniciar / Pausar*, *Reiniciar*, *Saltar fase* e indicador de estado del bloqueo.
  - **Dominios:** campo de ingreso con normalización automática de URLs (ej. `https://www.youtube.com/watch?v=...` → `youtube.com`), toggle activar/desactivar por dominio, eliminación y badge de estado.
  - **Ajustes:** duración configurable (por defecto 25 / 5 / 15 min y 4 ciclos), volumen, silencio, *tick-tock* opcional, sonidos de transición, estado del servicio XPC y botón para desactivar DNS seguro (DoH) en navegadores Chromium.

### 2. Temporizador, Sonidos y Notificaciones
- `PomodoroManager` (`@Observable`) calcula el tiempo restante contra una fecha objetivo (`targetEndDate: Date`) y se reconcilia al despertar el sistema (`NSWorkspace.didWakeNotification`), evitando desfases cuando la Mac entra en reposo.
- `SoundManager` sintetiza tonos armónicos limpios en memoria usando `AVAudioEngine` y `AVAudioPCMBuffer` (sin archivos de audio externos): acorde de inicio de enfoque, campana suave de descanso, tono de transición y *tick* sutil.
- `NotificationManager` envía notificaciones locales nativas al finalizar cada bloque.

### 3. Bloqueo de Dominios (`/etc/hosts` + `pfctl` vía XPC)
- **Servicio privilegiado (`PomodoroGlassHelper`):** binario `LaunchDaemon` (`com.pomodoroglass.helper`) que expone únicamente `ping()`, `applyBlock(domains:)` y `clearBlock()` por `NSXPCConnection`.
- **Validación estricta:** `DomainValidator` rechaza espacios, saltos de línea, metacaracteres de shell, direcciones IP y `localhost` antes de modificar archivos del sistema.
- **Edición atómica de `/etc/hosts`:** escribe a un archivo temporal con permisos `0644`, reemplaza atómicamente usando bloques delimitados por:
  ```text
  # BEGIN POMODORO_GLASS_BLOCKER
  127.0.0.1 youtube.com
  127.0.0.1 www.youtube.com
  ::1 youtube.com
  ::1 www.youtube.com
  # END POMODORO_GLASS_BLOCKER
  ```
  y ejecuta `dscacheutil -flushcache` + `killall -HUP mDNSResponder`.
- **Bloqueo de red con `pfctl`:** resuelve las IPv4/IPv6 reales de los dominios antes de escribir `/etc/hosts`, las carga en la tabla `<pomodoroglass_blocked>` (`anchor "com.pomodoroglass"`) y cierra conexiones TCP/QUIC activas (`pfctl -k`), logrando bloqueo inmediato incluso en pestañas ya abiertas o con DoH.
- **Fail-safe:** el bloqueo se activa al iniciar/reanudar *Enfoque* y se limpia automáticamente al pausar, entrar en descanso, reiniciar, cerrar la app (`applicationWillTerminate`) o al arrancar si no hay sesión activa.
- **Compatibilidad con navegadores:** `BrowserConfigManager` permite desactivar con un clic el DNS seguro (`DnsOverHttpsMode = "off"`, `BuiltInDnsClientEnabled = false`) en Chrome, Brave, Edge y Arc.

---

## Estructura del proyecto

```text
pomodoro-work-time/
├── Shared/
│   ├── BlockerXPCProtocol.swift        # Protocolo XPC, constantes y DomainValidator
│   └── Models.swift                    # PomodoroPhase, BlockedDomain, PomodoroSettings
├── PomodoroGlass/
│   ├── Info.plist                      # Metadata de app LSUIElement y AppIcon
│   ├── PomodoroGlassApp.swift          # @main App, AppDelegate y MenuBarExtra
│   ├── Resources/AppIcon.icns          # Ícono nativo estilo Glass
│   ├── Managers/
│   │   ├── PomodoroManager.swift       # Lógica del temporizador y persistencia
│   │   ├── SoundManager.swift          # Síntesis de audio con AVAudioEngine
│   │   ├── NotificationManager.swift   # Notificaciones locales
│   │   ├── BlockerClient.swift         # Cliente XPC y registro de LaunchDaemon
│   │   └── BrowserConfigManager.swift  # Desactivación de DoH en Chromium
│   └── Views/
│       ├── GlassStyles.swift           # NSVisualEffectView y modificadores Glass
│       ├── PopoverRootView.swift       # Navegación principal del popover
│       ├── TimerView.swift             # Vista del temporizador
│       ├── BlockedDomainsView.swift    # Gestión de dominios bloqueados
│       └── SettingsView.swift          # Ajustes y estado del servicio
├── PomodoroGlassHelper/
│   ├── main.swift                      # Listener NSXPCListener
│   ├── HelperService.swift             # Implementación XPC segura
│   ├── HostsFileEditor.swift           # Edición atómica de /etc/hosts + DNS flush
│   ├── PacketFilterBlocker.swift       # Anchor y tabla pfctl + pfctl -k
│   └── com.pomodoroglass.helper.plist  # Plist del LaunchDaemon
├── Scripts/
│   └── generate_icon.swift             # Generador vectorial del ícono 1024x1024
├── Tests/
│   └── ValidatorAndHostsTests.swift    # Pruebas de normalización, regex y /etc/hosts
└── build.sh                            # Script de compilación, firma e instalación
```

---

## Compilación, pruebas e instalación

### Compilar e instalar en `/Applications/PomodoroGlass.app`
```zsh
./build.sh --install
```

### Ejecutar pruebas unitarias
```zsh
swiftc -parse-as-library \
  Shared/BlockerXPCProtocol.swift \
  PomodoroGlassHelper/HostsFileEditor.swift \
  Tests/ValidatorAndHostsTests.swift \
  -o build/run_tests && ./build/run_tests
```

---

## Distribución a terceros

En su estado actual (compilación local con firma **ad-hoc** para arquitectura `arm64`):
- **Funciona en otra Mac Apple Silicon** si se copia a `/Applications/PomodoroGlass.app`, pero **Gatekeeper** la bloqueará al primer inicio al no estar firmada con certificado de desarrollador ni notarizada (el usuario tendría que autorizarla manualmente en *Ajustes del Sistema → Privacidad y seguridad* o ejecutar `xattr -cr /Applications/PomodoroGlass.app`), y deberá ingresar su contraseña de administrador una vez al pulsar *Autorizar servicio de bloqueo*.
- **Para distribución pública sin fricciones:**
  1. Firmar con certificado **Developer ID Application** y `--options runtime` (Hardened Runtime).
  2. Notarizar con `xcrun notarytool` y adjuntar el ticket con `xcrun stapler staple`.
  3. Compilar binario Universal (`arm64` + `x86_64`) si se requiere soporte para Macs Intel y distribuir en `.dmg` o `.pkg`.
