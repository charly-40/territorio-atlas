# Integración Android Auto - Territorio Atlas

Esta integración vive dentro del APK principal de Territorio Atlas. No crea una app separada, no usa `ContentProvider`, no usa IPC y no introduce sincronización entre aplicaciones.

## Qué se implementó

- `CarAppService` oficial en el mismo módulo Android del APK principal.
- Experiencia Android Auto declarada como categoría `NAVIGATION`.
- Vista de mapa operativo en modo solo lectura usando `MapWithContentTemplate` y `SurfaceCallback`.
- Lectura directa de la base `atlas.db` en modo `SQLiteDatabase.OPEN_READONLY`.
- Lectura de la sesión activa, ruta, frecuencia, clientes de la ruta y puntos recorridos.
- Ubicación GPS del dispositivo mediante `LocationManager`.
- Marcadores de clientes y marcador de posición actual.
- Resaltado del cliente más cercano.
- Detección de proximidad equivalente a `FollowModeService`:
  - radio de escaneo: 35 m,
  - radio de confirmación: 24 m,
  - mínimo de impactos: 2,
  - permanencia mínima: 7 s,
  - caducidad de evidencia: 18 s.
- Panel contextual de solo lectura al confirmar proximidad:
  - nombre,
  - ID,
  - distancia aproximada,
  - estado de visita,
  - disponibilidad de pedido sugerido cuando pueda resolverse desde una fuente compatible.

## Archivos principales

- `android/app/src/main/AndroidManifest.xml`
  - Declara permisos de ubicación, `androidx.car.app.ACCESS_SURFACE`, descriptor automotriz y `AtlasCarAppService`.
- `android/app/src/main/res/xml/automotive_app_desc.xml`
  - Declara la app como experiencia templated para Android Auto.
- `android/app/src/main/res/values/auto_integers.xml`
  - Define `min_car_api_level`.
- `android/app/src/main/kotlin/com/example/tracker_osm/auto/AtlasCarAppService.kt`
  - Punto de entrada de Android Auto.
- `android/app/src/main/kotlin/com/example/tracker_osm/auto/AtlasCarSession.kt`
  - Crea la pantalla inicial de Auto.
- `android/app/src/main/kotlin/com/example/tracker_osm/auto/AtlasAutoMapScreen.kt`
  - Coordina datos, GPS, proximidad, template y refrescos.
- `android/app/src/main/kotlin/com/example/tracker_osm/auto/AtlasReadOnlyDatabase.kt`
  - Adaptador read-only sobre `atlas.db`.
- `android/app/src/main/kotlin/com/example/tracker_osm/auto/OperationalMapRenderer.kt`
  - Render del mapa operativo sobre la `Surface` entregada por Android Auto.
- `android/app/src/main/kotlin/com/example/tracker_osm/auto/AutoDomain.kt`
  - Distancias, filtro de ubicación estable y proximidad.
- `android/app/src/main/kotlin/com/example/tracker_osm/auto/CarLocationSource.kt`
  - Fuente GPS para la sesión de Auto.

## Arquitectura

La experiencia de Auto se mantiene separada en el paquete Kotlin:

```text
com.example.tracker_osm.auto
```

La separación permite eliminar la funcionalidad retirando:

1. el paquete `auto`,
2. el servicio y metadatos de Auto en `AndroidManifest.xml`,
3. los recursos `automotive_app_desc.xml` y `auto_integers.xml`,
4. la dependencia `androidx.car.app:app`.

El flujo es:

```text
Android Auto host
  -> AtlasCarAppService
  -> AtlasCarSession
  -> AtlasAutoMapScreen
      -> AtlasReadOnlyDatabase lee atlas.db
      -> CarLocationSource recibe GPS
      -> FollowModeProximity calcula cliente cercano/proximidad
      -> OperationalMapRenderer dibuja mapa en Surface
      -> MapWithContentTemplate muestra panel contextual
```

## Garantía de solo lectura

La clase `AtlasReadOnlyDatabase` abre la base así:

```kotlin
SQLiteDatabase.openDatabase(dbFile.path, null, SQLiteDatabase.OPEN_READONLY)
```

No hay rutas de código con `INSERT`, `UPDATE`, `DELETE`, escritura de visitas, captura de pedidos, edición de clientes ni modificación de sesiones desde Android Auto.

## Instrucciones para probar con Desktop Head Unit

1. Abrir el proyecto principal en Android Studio.
2. Compilar e instalar el APK debug en un teléfono Android con Android Auto:

   ```powershell
   flutter build apk --debug
   adb install -r build/app/outputs/flutter-apk/app-debug.apk
   ```

3. En el teléfono:
   - abrir Android Auto,
   - activar modo desarrollador,
   - permitir fuentes desconocidas si aplica,
   - iniciar el servidor de Head Unit.

4. En Windows, reenviar el puerto:

   ```powershell
   adb forward tcp:5277 tcp:5277
   ```

5. Ejecutar DHU desde el SDK:

   ```powershell
   %LOCALAPPDATA%\Android\Sdk\extras\google\auto\desktop-head-unit.exe
   ```

6. En DHU debe aparecer Territorio Atlas como app compatible. Para ver datos reales, debe existir una sesión activa en Territorio Atlas y la base `atlas.db` debe contener clientes con `route`, `frequency`, `lat` y `lng`.

## Limitaciones técnicas encontradas

### 1. No se puede reutilizar directamente la pantalla Flutter del mapa

Android Auto no monta la UI de Flutter como una pantalla normal del teléfono. La integración oficial exige `CarAppService`, `Session`, `Screen` y templates de Android for Cars App Library.

Alternativa oficial usada: `MapWithContentTemplate` con `SurfaceCallback`.

### 2. `SurfaceCallback` no provee un mapa base

La API oficial entrega una `Surface` para dibujar, pero no proporciona por sí misma tiles, calles, etiquetas ni motor de mapa. Por eso el render actual dibuja una vista operativa: ruta/puntos, clientes, posición GPS y resaltado.

Alternativa oficial más cercana: seguir usando `MapWithContentTemplate` y renderizar sobre la `Surface` con Canvas, o integrar un motor de mapas compatible con renderizado sobre `Surface` y validarlo contra las políticas de Android Auto.

### 3. La lógica Dart existente no es invocable directamente desde `CarAppService`

El servicio de Android Auto está en Kotlin. Para llamar clases Dart existentes desde ahí haría falta introducir un `FlutterEngine`/`MethodChannel` o una capa nativa compartida. Eso sigue siendo el mismo proceso, pero es más invasivo y debe probarse cuidadosamente con el ciclo de vida de Android Auto.

Decisión actual: reutilizar la base y el esquema reales, y portar a Kotlin la parte pura de detección de proximidad con los mismos parámetros de `FollowModeService`.

### 4. Pedido sugerido no queda confirmado desde Kotlin

El cálculo de pedido sugerido existe del lado Dart/servicios de Territorio Atlas. En la base consultada por Kotlin no hay una fuente read-only inequívoca para marcar `hasSuggestedOrder = true` sin invocar esa lógica o persistir un snapshot.

Alternativas:

- exponer una consulta read-only mediante `FlutterEngine`/`MethodChannel` dentro del mismo proceso;
- persistir previamente un snapshot de sugerencias desde la app principal, no desde Android Auto;
- mantener el estado como no calculado en Android Auto hasta integrar una fuente oficial interna.

### 5. Validación de host para producción

En debug se usa `HostValidator.ALLOW_ALL_HOSTS_VALIDATOR` para permitir DHU. Para release debe configurarse una validación de host adecuada antes de distribución.

## Recomendación

Territorio Atlas sí puede ofrecer una experiencia Android Auto de solo lectura usando APIs públicas, siempre que se acepte el modelo oficial de templates y `SurfaceCallback`.

Lo que no puede ofrecerse de forma directa es “la misma pantalla Flutter del mapa” embebida tal cual en Android Auto. La ruta viable es mantener una pantalla nativa específica para Auto, alimentada por los mismos datos y, si se desea máxima reutilización de lógica, añadir después un puente interno con `FlutterEngine`/`MethodChannel` cuidadosamente acotado a consultas read-only.
