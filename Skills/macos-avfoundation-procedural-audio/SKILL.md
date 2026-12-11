---
name: macos-avfoundation-procedural-audio
description: Sintetizar efectos de sonido, campanas y alarmas armónicas en memoria con AVFoundation (AVAudioEngine + AVAudioPCMBuffer) sin depender de archivos de audio externos.
---

# Síntesis de Audio Procedural con `AVFoundation`

## Cuándo usar
- Apps nativas de macOS/iOS que requieren tonos limpios, campanas o alarmas configurables sin empaquetar MP3/WAV externos.

## Implementación
1. **Motor ligero:**
   - Usar `AVAudioEngine` + `AVAudioPlayerNode` conectados a `mainMixerNode` con formato `44_100 Hz` mono `Float32`.
   - Arrancar el motor bajo demanda (`engine.start()`) solo cuando se reproduce un sonido.
2. **Diseño de buffers en memoria:**
   - Pre-sintetizar `AVAudioPCMBuffer` de forma `lazy` con envolventes de ataque rápido (`5–15 ms`) y decaimiento exponencial (`exp(-t * decay)`).
   - Combinar armónicos (`1.0`, `2.0`, `3.0`, `4.2`) para timbres de campana y aplicar saturación suave (`tanh`) para evitar clipping en secuencias multi-pulso.
3. **Reproducción limpia:**
   - Usar `options: [.interrupts]` en `scheduleBuffer` para evitar superposiciones indeseadas y respetar `volume` + `isMuted`.
