---
name: macos-swiftc-app-bundle
description: Compilar, generar íconos (.icns), firmar y empaquetar apps nativas de macOS (SwiftUI + MenuBarExtra) usando solo Command Line Tools (swiftc) sin requerir Xcode.app.
---

# macOS SwiftUI App Bundle con `swiftc`

## Cuándo usar
- En máquinas macOS que solo tienen **Command Line Tools** (sin `Xcode.app` / `xcodebuild`).
- Cuando `swiftc` falla con `SwiftUIMacros` (`StateMacro`) al usar el SDK más reciente en CLT.

## Reglas clave
1. **Selección de SDK:** En Command Line Tools, si el SDK más nuevo (ej. `MacOSX27.2.sdk`) referencia `SwiftUIMacros` que solo viene en `Xcode.app`, prioriza el SDK anterior disponible en `/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk`.
2. **Estructura del bundle `.app`:**
   - `Contents/Info.plist` (`LSUIElement = true` para apps de barra de menú, `CFBundleIconFile = AppIcon`).
   - `Contents/MacOS/<AppName>` (compilado con `-parse-as-library`).
   - `Contents/Resources/AppIcon.icns`.
   - `Contents/Library/LaunchDaemons/<daemon>` + `<daemon>.plist` (si incluye helper).
3. **Generación de `AppIcon.icns`:**
   - Renderizar un PNG 1024×1024 con CoreGraphics/AppKit (`squircle` con margen ~10%).
   - Escalar los tamaños requeridos (`16`, `32`, `128`, `256`, `512` y `@2x`) con `sips -z`.
   - Empaquetar con `iconutil -c icns AppIcon.iconset -o AppIcon.icns`.
4. **Firma:**
   - Para uso local: `codesign --force --sign -` en binarios internos y `codesign --force --deep --sign -` en el `.app`.
   - Verificar siempre con `codesign --verify --deep --strict <App.app>`.
