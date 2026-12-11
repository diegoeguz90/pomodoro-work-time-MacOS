# Arquitectura del Sistema — Pomodoro Glass

## Diagrama de Componentes y Flujo XPC

```mermaid
flowchart LR
    UI["SwiftUI MenuBarExtra (Glass UI)"] --> PM["PomodoroManager (@Observable)"]
    PM --> SM["SoundManager (AVAudioEngine)"]
    PM --> NM["NotificationManager (UNUserNotificationCenter)"]
    PM --> BC["BlockerClient (SMAppService + NSXPCConnection)"]
    BC -->|"XPC: applyBlock / clearBlock / ping"| HD["PomodoroGlassHelper (root LaunchDaemon)"]
    HD --> DV["DomainValidator (Regex estricta)"]
    DV --> HFE["HostsFileEditor (/etc/hosts atómico 0644 + DNS flush)"]
    DV --> PFB["PacketFilterBlocker (pfctl anchor + pfctl -k)"]
```

## Ciclo de Vida y Fail-Safe del Bloqueo

```mermaid
stateDiagram-v2
    [*] --> Inactivo: "Al iniciar app -> clearBlock()"
    Inactivo --> EnfoqueActivo: "Iniciar / Reanudar -> applyBlock(domains)"
    EnfoqueActivo --> Pausado: "Pausar -> clearBlock()"
    Pausado --> EnfoqueActivo: "Reanudar -> applyBlock(domains)"
    EnfoqueActivo --> Descanso: "Fin de bloque o Saltar -> clearBlock() + Alarma"
    Descanso --> EnfoqueActivo: "Iniciar enfoque -> applyBlock(domains)"
    EnfoqueActivo --> [*]: "applicationWillTerminate -> clearBlockSynchronouslyOnExit()"
```
