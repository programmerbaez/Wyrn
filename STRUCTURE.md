# STRUCTURE — Wyrm 2.1.2

> Inventario de los archivos incluidos en esta entrega, generado a partir del árbol real. Compatibilidad objetivo: macOS 12+; implementación nativa SwiftUI / AppKit / AVFoundation.

## 1. Árbol de directorios

```text
MusicaLocal_2.1.2/
├── assets/
│   ├── AppIcon.png                # Icono anterior
│   └── dragonicon.png             # Fuente del icono de Wyrm
├── resources/
│   └── es.lproj/
│       ├── InfoPlist.strings
│       └── Localizable.strings
├── src/
│   ├── Models/
│   │   ├── AccentModel.swift
│   │   ├── ColumnLayout.swift
│   │   ├── Lyrics.swift
│   │   ├── LyricsfileTiming.swift
│   │   ├── PlaybackModels.swift
│   │   └── Track.swift
│   ├── Player/
│   │   └── Player.swift
│   ├── Services/
│   │   ├── AlbumArtworkStore.swift
│   │   ├── ArtworkDisk.swift
│   │   ├── ArtworkStore.swift
│   │   ├── AudioEnhancementEngine.swift
│   │   ├── AudioAtomics/           # Módulo C de operaciones atómicas para los callbacks de audio
│   │   ├── FilenameParser.swift
│   │   ├── ID3Metadata.swift
│   │   ├── M4AMetadata.swift
│   │   ├── MetadataRecognition.swift
│   │   ├── MetadataWriter.swift
│   │   ├── LibraryCache.swift
│   │   ├── LyricsStore.swift
│   │   ├── LyricsSync.swift
│   │   ├── NowPlayingBridge.swift
│   │   ├── PlaylistStore.swift
│   │   ├── SettingsStore.swift
│   │   ├── ShortcutManager.swift
│   │   ├── UpdateArchive/            # Interfaces ZIP de libarchive de macOS
│   │   ├── UpdateChecker.swift
│   │   └── UpdateInstaller.swift
│   ├── Structure/
│   │   ├── MiniPlayerController.swift
│   │   └── WindowChrome.swift
│   ├── Support/
│   │   ├── AboutMusicaLocal.swift
│   │   ├── Colors.swift
│   │   ├── Formatting.swift
│   │   ├── HelpMusicaLocal.swift
│   │   ├── SpanishMenuLocalization.swift
│   │   ├── Theme.swift
│   │   └── WindowUtilities.swift
│   └── Views/
│       ├── Components/
│       │   ├── AccentViews.swift
│       │   ├── ArtworkView.swift
│       │   ├── AudioLevelVisualizer.swift
│       │   └── PlaybackQueueView.swift
│       ├── Main/
│       │   ├── ColumnHeader.swift
│       │   ├── ContentView.swift
│       │   ├── HeaderBar.swift
│       │   ├── LyricsPlayerView.swift
│       │   ├── MetadataEditorView.swift
│       │   ├── PlayerBar.swift
│       │   └── TrackRow.swift
│       ├── MiniPlayer/
│       │   ├── MiniPlayerView.swift
│       │   └── MiniProgress.swift
│       └── Settings/
│           ├── InitialSetupView.swift
│           └── SettingsView.swift
├── tests/check-metadata.sh
├── tests/check-updates.sh
├── .gitignore
├── build.sh
├── build-compact.sh
├── LICENSE.md
├── MusicaLocal.swift
├── PRIVACIDAD.md
├── README.md
└── TERMINOS_Y_CONDICIONES.md
```

Al compilar se crean **`logs/`**, **`release/app/Wyrm.app`** como salidas locales del build. `build-compact.sh` crea después **`release/zip/Wyrm V2.1.2.zip`** y su `.sha256`.

## 2. Responsabilidad de los módulos

| Ruta | Función |
|---|---|
| `src/Models/AccentModel.swift` | Selección cromática según carátula y respaldo del sistema |
| `src/Models/ColumnLayout.swift` | Disposición de columnas en la biblioteca |
| `src/Models/LibraryGroup.swift` | Identidad de los filtros de artista, álbum y género |
| `src/Models/Lyrics.swift` | LRC tradicional y extendido, intervalos y búsqueda binaria por tiempo |
| `src/Models/LyricsfileTiming.swift` | Lectura de bloques temporales compatibles de Lyricsfile 1.0 |
| `src/Models/PlaybackModels.swift` | Estado de reproducción, reloj y modos |
| `src/Models/Track.swift` | Representación de las pistas y sus metadatos |
| `src/Player/Player.swift` | Reproducción, navegación, cola y coordinación de motores |
| `src/Services/AlbumArtworkStore.swift` | Agrupación de pistas y carátula compartida por álbum en `AlbumArt` |
| `src/Services/ArtworkDisk.swift` | Miniaturas y persistencia de carátulas |
| `src/Services/ArtworkStore.swift` | Carga de carátulas en memoria |
| `src/Services/ArtistPhotoStore.swift` | Fotos de fuentes oficiales, TIDAL y Wikimedia, atribución y caché `ArtistArt` |
| `src/Services/AudioEnhancementEngine.swift` | AVAudioEngine y perfiles experimentales de ecualización |
| `src/Services/AudioAtomics/` | Publicación del nivel RMS y final de segmento con operaciones atómicas sin bloqueos |
| `src/Services/FilenameParser.swift` | Extracción de datos desde nombres de archivos |
| `src/Services/LibraryCache.swift` | Cache de biblioteca y directorio de datos |
| `src/Services/LyricsStore.swift` | Prioridad del LRC local, consultas secuenciales a LRCLIB y caché atómica de letras y resultados negativos |
| `src/Services/LyricsSync.swift` | Sincronización reanudable, reintentos por pista, progreso y cancelación desde Ajustes |
| `src/Services/NowPlayingBridge.swift` | Integración de información multimedia y comandos remotos macOS |
| `src/Services/PlaylistStore.swift` | Guarda y recupera las listas de reproducción como archivos `.js` con datos JSON |
| `src/Services/SettingsStore.swift` | Lectura y guardado de settings.json |
| `src/Services/ShortcutManager.swift` | Atajos configurables |
| `src/Services/UpdateChecker.swift` | Consulta GitHub Releases, compara versiones y presenta la preparación manual |
| `src/Services/UpdateInstaller.swift` | Verifica y extrae el ZIP con libarchive en una carpeta privada para instalar manualmente |
| `src/Structure/MiniPlayerController.swift` | Gestión del NSPanel compacto y ampliado |
| `src/Structure/WindowChrome.swift` | Comportamiento y semáforos de ventanas |
| `src/Support/AboutMusicaLocal.swift` | Ventana Acerca de y lector de documentos legales |
| `src/Support/Colors.swift` | Paleta y colores de interfaz |
| `src/Support/Formatting.swift` | Funciones de formateo |
| `src/Support/HelpMusicaLocal.swift` | Ayuda integrada en español |
| `src/Support/SpanishMenuLocalization.swift` | Localización del menú de macOS |
| `src/Support/Theme.swift` | Temas y apariencia |
| `src/Support/WindowUtilities.swift` | Funciones auxiliares de ventana |
| `src/Views/Components/AccentViews.swift` | Fondos con materiales y acento |
| `src/Views/Components/GlassPanels.swift` | Paneles flotantes y tarjetas de cristal de la ventana principal |
| `src/Views/Components/ArtworkView.swift` | Representación de carátulas |
| `src/Views/Components/AudioLevelVisualizer.swift` | Visualizador de amplitud con cinco estilos |
| `src/Views/Components/PlaybackQueueView.swift` | Cola actual e interacción |
| `src/Views/Main/ColumnHeader.swift` | Cabeceras de columnas |
| `src/Views/Main/LibraryBrowserWindow.swift` | Ventana de exploración alfabética de artistas, álbumes y géneros, con imágenes para artistas y álbumes |
| `src/Views/Main/ContentView.swift` | Vista de biblioteca y reproductor principal |
| `src/Views/Main/HeaderBar.swift` | Cabecera principal |\n| `src/Views/Main/HomeDashboardView.swift` | Inicio estilo Apple Music, navegación lateral, álbum destacado, álbumes recientes y listas locales |
| `src/Views/Main/LyricsPlayerView.swift` | Vista de letras sincronizadas de hasta tres líneas, con lectura directa del motor y navegación independiente del resaltado |
| `src/Views/Components/PlaybackProgressSlider.swift` | Barra de progreso compartida con previsualización de tiempo bajo el cursor |
| `src/Views/Main/PlayerBar.swift` | Controles, volumen, progreso y visualizador |
| `src/Views/Main/TrackRow.swift` | Fila de canción y resaltado activo |
| `src/Views/MiniPlayer/MiniPlayerView.swift` | Interfaz mini compacta y ampliada |
| `src/Views/MiniPlayer/MiniProgress.swift` | Progreso del mini reproductor |
| `src/Views/Settings/InitialSetupView.swift` | Asistente de configuración inicial |
| `src/Views/Settings/SettingsView.swift` | Preferencias de aspecto, audio, visualizador, caché y atajos |

### Edición individual de etiquetas

`MetadataEditorView` se abre desde el menú contextual de `ContentView`. `MetadataRecognition` separa la búsqueda de grabaciones por texto, las ediciones y la portada. `MetadataWriter`, `ID3Metadata` y `M4AMetadata` escriben las etiquetas confirmadas en una copia temporal sin recodificar el audio. El reproductor autoriza el reemplazo al cerrar el acceso al archivo seleccionado y actualiza la pista y la cola por ruta. La recarga invalida la miniatura y el color guardado para esa pista.

## 3. Relación entre subsistemas

```mermaid
flowchart TD
    A[MusicaLocal.swift: entrada] --> B[ContentView: biblioteca]
    A --> C[SettingsView: preferencias]
    A --> D[InitialSetupView: primera apertura]
    A --> E[Player: estado compartido]
    E --> F[AVAudioPlayer: reproducción normal]
    E --> G[AudioEnhancementEngine: opcional]
    E --> H[NowPlayingBridge: sistema multimedia]
    E --> I[MiniPlayerController: panel flotante]
    B --> J[TrackRow y PlayerBar]
    B --> K[PlaybackQueueView]
    J --> L[AccentModel / ArtworkStore]
    E --> M[LibraryCache / ArtworkDisk]
    C --> N[SettingsStore: settings.json]
    D --> N
```

**Touch Bar:** no existen controles `NSTouchBar` personalizados ni asignaciones manuales de `NSApp.applicationIconImage`. El icono nativo se obtiene de `AppIcon.icns` declarado en `Info.plist`. macOS conserva la gestión de su Touch Bar, Control Strip y controles multimedia; `NowPlayingBridge` publica los metadatos de reproducción. La aparición y posición del icono quedan bajo control del sistema.

## 4. Flujo de usuario y persistencia

```mermaid
flowchart TD
    A[Iniciar Wyrm] --> B{Primera apertura?}
    B -->|Sí| C[Asistente: bienvenida y acuerdos]
    C --> D[Importar ajustes o crear nuevos]
    D --> E[Apariencia, atajos, audio y visualizador]
    E --> F[Elegir carpeta de música]
    F --> G[Guardar settings.json]
    B -->|No| H[Restaurar settings.json]
    G --> I[Mostrar reproductor]
    H --> I
    I --> J[Escanear o recuperar biblioteca]
    J --> K[Carátulas y pistas disponibles]
    K --> L[Reproducir / pausar / cola]
```

La biblioteca y las preferencias se almacenan habitualmente en:

```text
~/Library/Application Support/MusicaLocal/
├── Artworks/
├── library.json
├── Playlist/
└── settings.json
```

`settings.json` guarda tema, modo de acento, hexadecimal si es un color personalizado, transparencia, visualizador, carpeta, estado de la caché, audio y atajos. Las carátulas y metadatos se guardan por separado.

## 5. Flujo de compilación

```mermaid
flowchart TD
    A[./build.sh] --> B[Verificar macOS y swiftc]
    B --> C[Encontrar MusicaLocal.swift y src/**/*.swift]
    C --> D[swiftc -parse-as-library -O]
    D --> E{Compiló?}
    E -->|No| F[Registrar fallo, preservar app anterior]
    E -->|Sí| G[Generar Info.plist y recursos en app temporal]
    G --> H[Crear icono AppIcon.icns]
    H --> I[Validar y publicar Wyrm.app]
    I --> J[Escribir registro de compilación]
```

El script construye en un directorio temporal y solo reemplaza la aplicación anterior al completar las verificaciones. Los porcentajes indican etapas, no progreso continuo del compilador.

## 6. Convenciones de mantenimiento

- **Añadir vistas:** colocarlas en `src/Views/` según su responsabilidad; evitar `VStack` con más de diez hijos directos por compatibilidad SwiftUI en Monterey.
- **Añadir servicios:** usar `src/Services/`; no crear un segundo reproductor si se puede reutilizar `Player`.
- **Cambiar persistencia:** actualizar `SettingsStore` y, cuando corresponda, el asistente inicial, manteniendo compatibilidad con `settings.json` anterior.
- **Cambiar empaquetado:** actualizar `build.sh` y verificar `Info.plist`, recursos españoles y documentos legales.
- **Touch Bar:** no reinstalar `window.touchBar`, `NSTouchBarDelegate` ni controles personalizados sin pruebas específicas en hardware A1707.
- **Pruebas:** compilar en macOS 12 Intel, verificar audio, mini ventanas, arranque, atajos, ajustes y el comportamiento de la Touch Bar al cambiar de aplicación.

## 7. Documentación relacionada

- [`README.md`](README.md): instalación, funcionalidades y operación.
- [`LICENSE.md`](LICENSE.md), [`TERMINOS_Y_CONDICIONES.md`](TERMINOS_Y_CONDICIONES.md), [`PRIVACIDAD.md`](PRIVACIDAD.md): documentos legales.

## Registro nativo del icono (v1.0)

`build.sh` genera `AppIcon.icns` y lo declara con `CFBundleIconFile`, junto con `LSApplicationCategoryType = public.app-category.music`. El código de inicio no modifica el icono con AppKit. Esto evita personalizar la Touch Bar y delega su interfaz al sistema.
