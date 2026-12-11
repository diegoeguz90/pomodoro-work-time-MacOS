---
name: macos-xpc-privileged-blocker
description: Implementar un servicio privilegiado LaunchDaemon + NSXPCConnection en macOS para edición atómica de /etc/hosts y bloqueo de red con pfctl, incluyendo fallback para builds ad-hoc.
---

# Privileged Helper XPC (`/etc/hosts` + `pfctl`) en macOS

## Cuándo usar
- Apps de productividad, control parental o firewall que necesitan modificar `/etc/hosts` o reglas de `pfctl` sin pedir contraseña en cada sesión.

## Patrón recomendado
1. **Contrato XPC mínimo (`@objc protocol`):**
   - Exponer solo comandos acotados (`ping`, `applyBlock(domains:)`, `clearBlock()`).
2. **Validación estricta en el helper:**
   - Nunca confiar en la entrada del cliente; validar cada dominio con regex RFC antes de tocar el sistema.
3. **Edición atómica de `/etc/hosts`:**
   - Aislar entradas entre marcadores exactos (`# BEGIN ...` / `# END ...`).
   - Escribir a archivo temporal en `/etc/`, aplicar `chmod(..., 0o644)` y reemplazar con `rename(2)`.
   - Ejecutar `dscacheutil -flushcache` y `killall -HUP mDNSResponder`.
4. **Refuerzo con `pfctl`:**
   - Resolver las IPs reales antes de escribir `/etc/hosts`.
   - Cargar una tabla persistente en un `anchor` dedicado (`/etc/pf.anchors/<id>`) y cerrar estados activos (`pfctl -k`) para cortar conexiones HTTP/3/QUIC ya abiertas o navegadores con DoH.
5. **Registro del daemon:**
   - Intentar `SMAppService.daemon(plistName:)` (para builds con Developer ID).
   - En builds *ad-hoc*, instalar el plist en `/Library/LaunchDaemons/` con `launchctl bootstrap system` mediante diálogo nativo de administrador una única vez.
6. **Fail-safe:**
   - Limpiar bloqueos al iniciar la app si no hay sesión activa y de forma síncrona en `applicationWillTerminate`.
