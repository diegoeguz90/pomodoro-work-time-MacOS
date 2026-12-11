# Agents.md — Guía para Agentes de IA

Este documento define las reglas, contexto técnico y flujos de verificación obligatorios para cualquier agente de IA que trabaje sobre **Pomodoro Glass (`pomodoro-work-time-MacOS`)**.

---

## 1. Contexto del Proyecto
- **Plataforma:** macOS 14.0+ (`arm64-apple-macosx14.0`).
- **Stack:** Swift 6, SwiftUI (`MenuBarExtra`), AppKit (`NSVisualEffectView`, `NSWorkspace`, `NSAppleScript`), `AVFoundation`, `UserNotifications`, `ServiceManagement` (`SMAppService`), XPC (`NSXPCConnection`) y `pfctl`.
- **Arquitectura de dos targets:**
  1. `PomodoroGlass/` — Aplicación principal (`LSUIElement = true`) en barra de menú.
  2. `PomodoroGlassHelper/` — `LaunchDaemon` privilegiado (`com.pomodoroglass.helper`) ejecutado como `root` por `launchd`.
  3. `Shared/` — Protocolo XPC (`BlockerXPCProtocol`), constantes y validación estricta (`DomainValidator`).

---

## 2. Reglas de Diseño y Seguridad (Invariantes)

1. **Validación estricta de dominios:**
   - Todo dominio debe pasar por `DomainValidator.normalize(_:)` en la UI y volver a validarse con `DomainValidator.isValidDomain(_:)` dentro del helper privilegiado antes de tocar `/etc/hosts` o `pfctl`.
   - Nunca permitir espacios, saltos de línea, metacaracteres de shell, direcciones IP ni `localhost`.
2. **Edición segura y atómica de `/etc/hosts`:**
   - Nunca sobrescribir el contenido del usuario. Usar exclusivamente el bloque delimitado por `# BEGIN POMODORO_GLASS_BLOCKER` y `# END POMODORO_GLASS_BLOCKER`.
   - Escribir a archivo temporal con permisos `0644`, reemplazar atómicamente con `rename(2)` y ejecutar `dscacheutil -flushcache` + `killall -HUP mDNSResponder`.
3. **Bloqueo fail-safe:**
   - Activar bloqueo (`/etc/hosts` + tabla `pfctl`) únicamente al iniciar o reanudar la fase `.focus`.
   - Limpiar automáticamente al pausar, entrar en descanso, reiniciar, al iniciar la app sin sesión activa y en `applicationWillTerminate`.
4. **Temporizador resistente a reposo:**
   - `PomodoroManager` debe calcular el tiempo restante usando `targetEndDate: Date` y reconciliarse en `NSWorkspace.didWakeNotification`, nunca depender solo de contadores incrementales de `Timer`.
5. **Compilación con Command Line Tools (sin Xcode.app):**
   - Si no hay `Xcode.app`, `MacOSX27.2.sdk` puede fallar por ausencia de `SwiftUIMacros` (`StateMacro`). `build.sh` selecciona automáticamente `MacOSX26.5.sdk` cuando está disponible.

---

## 3. Comandos de Compilación, Pruebas e Instalación

- **Compilar, firmar (ad-hoc) e instalar en `/Applications/PomodoroGlass.app`:**
  ```zsh
  ./build.sh --install
  ```
- **Ejecutar pruebas unitarias:**
  ```zsh
  swiftc -parse-as-library \
    Shared/BlockerXPCProtocol.swift \
    PomodoroGlassHelper/HostsFileEditor.swift \
    Tests/ValidatorAndHostsTests.swift \
    -o build/run_tests && ./build/run_tests
  ```
- **Verificar firma del bundle:**
  ```zsh
  codesign --verify --deep --strict /Applications/PomodoroGlass.app
  ```

---

## 4. Checklist al Hacer Cambios
1. Si modificas `PomodoroGlassHelper/`, el usuario debe recargar el daemon en **Ajustes → Reparar** (o mediante `launchctl bootout/bootstrap`) para que `launchd` tome el nuevo binario.
2. Verifica que `build.sh --install` termine con código `0` y sin warnings.
3. Ejecuta `Tests/ValidatorAndHostsTests.swift` después de cualquier cambio en `Shared/` o `PomodoroGlassHelper/`.
4. Actualiza `Logs.md` con la fecha, cambios realizados y verificación ejecutada.
