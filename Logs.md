# Logs.md — Registro de Agentes

Registro cronológico de las tareas, decisiones técnicas y verificaciones ejecutadas por el agente durante la construcción de **Pomodoro Glass**.

---

## Sesión 2026-12-11

### 1. Implementación inicial de la aplicación y helper XPC
- **Acciones:**
  - Creación de [Shared/BlockerXPCProtocol.swift](Shared/BlockerXPCProtocol.swift) y [Shared/Models.swift](Shared/Models.swift).
  - Implementación de `PomodoroGlassHelper` ([main.swift](PomodoroGlassHelper/main.swift), [HelperService.swift](PomodoroGlassHelper/HelperService.swift), [HostsFileEditor.swift](PomodoroGlassHelper/HostsFileEditor.swift)) con edición atómica `0644` de `/etc/hosts` y flush DNS.
  - Implementación de `PomodoroGlass` ([PomodoroManager.swift](PomodoroGlass/Managers/PomodoroManager.swift), [SoundManager.swift](PomodoroGlass/Managers/SoundManager.swift), [NotificationManager.swift](PomodoroGlass/Managers/NotificationManager.swift), [BlockerClient.swift](PomodoroGlass/Managers/BlockerClient.swift)) y vistas Glass ([GlassStyles.swift](PomodoroGlass/Views/GlassStyles.swift), [PopoverRootView.swift](PomodoroGlass/Views/PopoverRootView.swift), [TimerView.swift](PomodoroGlass/Views/TimerView.swift), [BlockedDomainsView.swift](PomodoroGlass/Views/BlockedDomainsView.swift), [SettingsView.swift](PomodoroGlass/Views/SettingsView.swift)).
  - Creación de [build.sh](build.sh) y [Tests/ValidatorAndHostsTests.swift](Tests/ValidatorAndHostsTests.swift).
- **Incidencias resueltas:**
  - Corrección de aislamiento `@MainActor` en argumentos por defecto de `PomodoroManager.init`.
  - Uso de `MacOSX26.5.sdk` en `build.sh` para compilar con Swift Command Line Tools sin error de plugin `SwiftUIMacros`.
- **Verificación:** `./build.sh --install` (`0`), `codesign --verify --deep --strict` (`CODESIGN OK`), `Tests/ValidatorAndHostsTests.swift` (`ALL TESTS PASSED`).

### 2. Generación de ícono nativo (`AppIcon.icns`)
- **Acciones:**
  - Creación de [Scripts/generate_icon.swift](Scripts/generate_icon.swift) para renderizar ícono vectorial 1024×1024 estilo Glass.
  - Generación de [PomodoroGlass/Resources/AppIcon.icns](PomodoroGlass/Resources/AppIcon.icns) mediante `sips` + `iconutil` y registro en [PomodoroGlass/Info.plist](PomodoroGlass/Info.plist).
- **Verificación:** Recompilación e instalación limpia en `/Applications/PomodoroGlass.app`.

### 3. Diagnóstico y autorización del LaunchDaemon sin Apple Developer ID
- **Diagnóstico:** `sfltool dumpbtm` confirmó que `SMAppService.daemon` no lista binarios con firma *ad-hoc* en *Ítems de inicio y extensiones*.
- **Acciones:**
  - Actualización de [BlockerClient.swift](PomodoroGlass/Managers/BlockerClient.swift) para usar instalación única en `/Library/LaunchDaemons/com.pomodoroglass.helper.plist` (`launchctl bootstrap system`) mediante diálogo nativo de administrador (`NSAppleScript`), manteniendo `SMAppService` como ruta primaria para builds con Developer ID.
  - Adición de botones directos de autorización en `TimerView`, `BlockedDomainsView` y `SettingsView`.

### 4. Bloqueo de red con `pfctl` y compatibilidad DoH de navegadores
- **Diagnóstico:** `/etc/hosts` y `dscacheutil` resolvían correctamente a `127.0.0.1` / `::1`, pero navegadores con DNS-over-HTTPS (DoH) o conexiones QUIC/TCP abiertas mantenían acceso.
- **Acciones:**
  - Creación de [PomodoroGlassHelper/PacketFilterBlocker.swift](PomodoroGlassHelper/PacketFilterBlocker.swift) para bloquear IPs resueltas mediante `pfctl` (`anchor "com.pomodoroglass"`, tabla `<pomodoroglass_blocked>`) y cerrar estados activos (`pfctl -k`).
  - Creación de [PomodoroGlass/Managers/BrowserConfigManager.swift](PomodoroGlass/Managers/BrowserConfigManager.swift) y botón en `SettingsView` para desactivar `DnsOverHttpsMode` en Chrome, Brave, Edge y Arc.
- **Verificación:** Recompilación, instalación y ejecución de `ValidatorAndHostsTests` (`ALL TESTS PASSED`).

### 5. Mejora de alarma y documentación del proyecto
- **Acciones:**
  - Actualización de [SoundManager.swift](PomodoroGlass/Managers/SoundManager.swift) con alarma armónica de 3 pulsos ascendentes (~3.2 s) y botón **Probar alarma de descanso** en [SettingsView.swift](PomodoroGlass/Views/SettingsView.swift).
  - Documentación en [README.md](README.md), [Agents.md](Agents.md), [Logs.md](Logs.md), `Skills/`, `Artefactos/` y [.gitignore](.gitignore).

### 6. Migración de UI de barra de menú a AppKit (`NSStatusItem` + `NSPopover`)
- **Acciones:**
  - Reemplazo de `MenuBarExtra` (`.menuBarExtraStyle(.window)`) en [PomodoroGlassApp.swift](PomodoroGlass/PomodoroGlassApp.swift) por punto de entrada AppKit puro (`PomodoroGlassMain` + `AppDelegate`) con `NSStatusItem`, `NSPopover` y `NSHostingController` configurado con `sizingOptions = [.preferredContentSize]`, observando cambios de `PomodoroManager` mediante `withObservationTracking`.
  - Ajuste de [PopoverRootView.swift](PomodoroGlass/Views/PopoverRootView.swift) con `.fixedSize(horizontal: false, vertical: true)` y eliminación del borde `RoundedRectangle(cornerRadius: 16)` redundante para evitar recortes o desajustes con el marco nativo de `NSPopover`.
  - Ajuste de [BlockedDomainsView.swift](PomodoroGlass/Views/BlockedDomainsView.swift) usando `ViewThatFits(in: .vertical)` para que la lista de dominios se ajuste a su contenido cuando hay pocos ítems y haga scroll hasta `190` pt cuando crece.
- **Verificación:** `./build.sh --install` (`0`, sin warnings), `codesign --verify --deep --strict /Applications/PomodoroGlass.app` (`0`), `Tests/ValidatorAndHostsTests.swift` (`ALL TESTS PASSED`).

---

## Sesión 2026-12-12

### 7. Mejora de notificaciones del sistema y alerta visual flotante (Glass HUD)
- **Acciones:**
  - Actualización de [Shared/Models.swift](Shared/Models.swift) (`PomodoroSettings`) con `systemNotificationsEnabled` y `floatingAlertEnabled` (ambos `true` por defecto) y decodificación retrocompatible (`init(from:)`).
  - Mejora de [PomodoroGlass/Managers/NotificationManager.swift](PomodoroGlass/Managers/NotificationManager.swift) con `UNUserNotificationCenterDelegate` (presentación en primer plano `[.banner, .list]`, nivel `.timeSensitive`, categoría interactiva `Iniciar siguiente fase`), seguimiento de `authorizationStatus` y acceso directo a Ajustes de Notificaciones de macOS.
  - Creación de [PomodoroGlass/Views/PhaseAlertWindowController.swift](PomodoroGlass/Views/PhaseAlertWindowController.swift) con `NSPanel` flotante no activante (`PhaseAlertView`) estilo Glass en la parte superior central de la pantalla, botón directo para iniciar la siguiente fase y auto-cierre tras 16 s (pausado al pasar el cursor).
  - Integración en [PomodoroGlass/Managers/PomodoroManager.swift](PomodoroGlass/Managers/PomodoroManager.swift), nueva tarjeta **Notificaciones** con botón **Probar notificación** en [PomodoroGlass/Views/SettingsView.swift](PomodoroGlass/Views/SettingsView.swift) y registro en [build.sh](build.sh).
- **Verificación:** `./build.sh --install` (`0`, sin warnings), `codesign --verify --deep --strict /Applications/PomodoroGlass.app` (`0`), `Tests/ValidatorAndHostsTests.swift` (`ALL TESTS PASSED`).

### 8. Endurecimiento de notificaciones nativas de macOS y bloqueo absoluto (Facebook/Meta)
- **Acciones:**
  - Actualización de [PomodoroGlass/Managers/NotificationManager.swift](PomodoroGlass/Managers/NotificationManager.swift) con guarda estricta `isBundledApp` (`Bundle.main.bundleURL.pathExtension == "app"`), inicialización explícita `configure()`, sincronización de `isSystemNotificationsEnabled` y `willPresent` condicionado devolviendo `[.banner, .list, .sound]` (solo notificaciones nativas de macOS al completar fases).
  - Eliminación de `PhaseAlertWindowController.swift` y de `floatingAlertEnabled` en [Shared/Models.swift](Shared/Models.swift), [PomodoroGlass/Managers/PomodoroManager.swift](PomodoroGlass/Managers/PomodoroManager.swift), [PomodoroGlass/Views/SettingsView.swift](PomodoroGlass/Views/SettingsView.swift) y [build.sh](build.sh) para no mostrar burbujas flotantes en pantalla.
  - Adición de `DomainExpander` en [Shared/BlockerXPCProtocol.swift](Shared/BlockerXPCProtocol.swift) e integración en [PomodoroGlassHelper/HostsFileEditor.swift](PomodoroGlassHelper/HostsFileEditor.swift) y [PomodoroGlassHelper/PacketFilterBlocker.swift](PomodoroGlassHelper/PacketFilterBlocker.swift) para expandir subdominios/dominios asociados (`web.facebook.com`, `m.facebook.com`, `fb.com`, `fbcdn.net`, etc.), bloquear los prefijos CIDR completos de Meta incluyendo `57.144.0.0/14` y `163.70.128.0/17`, consultar DNS externo (`dig @1.1.1.1`) contra evasión por DoH, garantizar salto de línea final en `/etc/pf.anchors/com.pomodoroglass` y `/etc/pf.conf` (evitando `syntax error` en `pfctl`), y reducir actualizaciones de `remainingSeconds` en [PomodoroGlass/Managers/PomodoroManager.swift](PomodoroGlass/Managers/PomodoroManager.swift) a 1 Hz.
  - Ajuste en [PomodoroGlass/Views/PopoverRootView.swift](PomodoroGlass/Views/PopoverRootView.swift) manteniendo el ancho `344` pt y agregando `.lineLimit(1)`/`.fixedSize(horizontal: true, vertical: false)` en las etiquetas de pestañas.
  - Inicialización en `AppDelegate.applicationDidFinishLaunching` ([PomodoroGlass/PomodoroGlassApp.swift](PomodoroGlass/PomodoroGlassApp.swift)), agregado de `NSUserNotificationAlertStyle = banner` en [PomodoroGlass/Info.plist](PomodoroGlass/Info.plist), actualización de [build.sh](build.sh) usando `ditto` + `lsregister -f` y pruebas unitarias en [Tests/ValidatorAndHostsTests.swift](Tests/ValidatorAndHostsTests.swift) y [Tests/NotificationManagerTests.swift](Tests/NotificationManagerTests.swift).
- **Verificación:** `./build.sh --install` (`0`, sin warnings), `codesign --verify --deep --strict /Applications/PomodoroGlass.app` (`0`), `Tests/ValidatorAndHostsTests.swift` (`ALL TESTS PASSED`), `Tests/NotificationManagerTests.swift` (`ALL NOTIFICATION TESTS PASSED`).
