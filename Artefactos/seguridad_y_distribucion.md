# Seguridad, Red y Distribución

## 1. Capas de Bloqueo
| Capa | Mecanismo | Qué bloquea | Limpieza al desactivar |
| :--- | :--- | :--- | :--- |
| DNS Local | `/etc/hosts` (`127.0.0.1` y `::1`) + `dscacheutil -flushcache` + `killall -HUP mDNSResponder` | Resolución estándar del sistema y apps nativas | Elimina únicamente el bloque `# BEGIN POMODORO_GLASS_BLOCKER` ... `# END POMODORO_GLASS_BLOCKER` |
| Firewall (`pfctl`) | `anchor "com.pomodoroglass"` + tabla `<pomodoroglass_blocked>` + `pfctl -k` | Conexiones TCP/QUIC ya abiertas, DoH y proxies locales | `pfctl -a com.pomodoroglass -t pomodoroglass_blocked -T flush` |
| Navegadores Chromium | `UserDefaults` (`DnsOverHttpsMode = "off"`, `BuiltInDnsClientEnabled = false`) | Evita que Chrome, Brave, Edge o Arc salten `/etc/hosts` | Configurable bajo demanda en *Ajustes* |

## 2. Validación de Entradas
- `DomainValidator.normalize` extrae el `host` mediante `URLComponents`, elimina `www.` y punto final, y valida con regex RFC.
- `HelperService` vuelve a validar cada dominio antes de escribir `/etc/hosts` o invocar `pfctl`.

## 3. Guía de Distribución
- **Uso local / equipo técnico (firma ad-hoc):**
  - Copiar `PomodoroGlass.app` a `/Applications/`.
  - En otra Mac, ejecutar `xattr -cr /Applications/PomodoroGlass.app` si Gatekeeper muestra advertencia.
- **Distribución pública (sin advertencias de Gatekeeper):**
  - Requiere membresía **Apple Developer Program** (\$99 USD/año), certificado **Developer ID Application** (`--options runtime`) y notarización con `xcrun notarytool` + `xcrun stapler staple`.
