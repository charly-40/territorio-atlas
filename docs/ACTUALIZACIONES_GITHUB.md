# Sistema de actualizaciones desde GitHub

## Objetivo

Territorio Atlas consulta un repositorio publico independiente para detectar y
descargar APKs publicados como GitHub Releases. El codigo fuente permanece en el
repositorio privado del proyecto; los APKs se distribuyen desde:

`charly-40/territorio-atlas-releases`

El mecanismo de actualizacion no modifica licenciamiento, catalogos
comerciales, pedidos, visitas, impuestos, combos ni persistencia.

## Fuente de version instalada

La version instalada se obtiene con `package_info_plus`, que lee la version
empacada por Flutter desde `pubspec.yaml`.

Ejemplo vigente:

```yaml
version: 1.0.0+1
```

Esto representa:

- `versionName = 1.0.0`
- `buildNumber/versionCode = 1`

No existe una segunda fuente de version dentro del sistema de actualizacion.

## Repositorio y manifiesto

La configuracion central esta en `lib/updates/app_update_config.dart`.

Manifiesto publico esperado:

```json
{
  "version": "1.0.0",
  "build": 1,
  "mandatory": 0,
  "title": "Nueva version de Territorio Atlas",
  "message": "Nueva version disponible.",
  "releaseTag": "v1.0.0",
  "apkAsset": "TerritorioAtlas.apk"
}
```

Reglas estrictas:

- `version`: texto obligatorio no vacio.
- `build`: entero obligatorio mayor que 0.
- `mandatory`: entero obligatorio, solamente `0` o `1`.
- `releaseTag`: texto obligatorio no vacio.
- `apkAsset`: texto obligatorio no vacio.
- `title` y `message`: textos opcionales; si faltan se usan textos neutros.

Valores como `true`, `false`, `"1"`, `2` o `null` en `mandatory` invalidan el
manifiesto. Un manifiesto invalido no bloquea la aplicacion ni descarga APKs.

## Comparacion de versiones

La comparacion principal usa `build`.

- Si `build remoto > build instalado`, hay actualizacion.
- Si `build remoto <= build instalado`, no hay actualizacion.
- La version textual se muestra al usuario, pero no decide la actualizacion.

## Flujo de arranque

`AppUpdateGate` envuelve a `LicenseGate` en `lib/app/app.dart`.

Flujo:

```text
App
-> AppUpdateGate
-> LicenseGate
-> flujo normal de TA
```

Si no hay actualizacion, GitHub no responde o el manifiesto es invalido, TA
continua normalmente.

## Actualizacion opcional

Cuando `mandatory = 0` y existe un build superior:

- se muestra version instalada y disponible;
- se muestra titulo y mensaje del manifiesto;
- el usuario puede elegir `Actualizar ahora` o `Mas tarde`;
- `Mas tarde` permite continuar normalmente.

## Actualizacion obligatoria

Cuando `mandatory = 1` y existe un build superior:

- se muestra una pantalla bloqueante;
- no se ofrece una accion para continuar sin actualizar;
- el usuario puede iniciar la descarga e instalacion;
- si la instalacion falla, TA permanece en esa pantalla mientras la politica de
  actualizacion obligatoria siga vigente.

La ausencia de red o un manifiesto invalido no se interpretan como una
actualizacion obligatoria.

## GitHub Release y APK

El servicio consulta la Release indicada por `releaseTag` mediante la API
publica de GitHub:

```text
GET /repos/charly-40/territorio-atlas-releases/releases/tags/{releaseTag}
```

Luego busca un asset cuyo `name` coincida exactamente con `apkAsset`.

No se usan tokens, PATs, credenciales ni repositorios privados para esta
consulta.

## Verificacion SHA-256

GitHub Releases expone `digest` para los assets. TA exige que el asset tenga:

```text
sha256:<64 hex chars>
```

Flujo:

```text
descargar APK
-> calcular SHA-256 local
-> comparar con digest GitHub
-> solo si coincide, abrir instalador Android
```

Si el SHA-256 no coincide, el APK descargado se elimina y no se instala.

## Instalacion Android

El APK se descarga en el directorio temporal/cache de la app bajo `ta_updates`.
Android recibe un `content://` generado por `FileProvider`, no una ruta privada
directa ni una URL remota.

Configuracion Android:

- `android.permission.REQUEST_INSTALL_PACKAGES`
- `androidx.core.content.FileProvider`
- paths limitados al cache `ta_updates/`
- `MainActivity` expone un `MethodChannel` acotado para abrir el instalador

En Android 8 o superior, si la app no tiene permiso para solicitar
instalaciones, se informa el estado `permissionRequired` y la UI ofrece abrir la
pantalla de autorizacion del sistema.

## Manejo de errores

El sistema registra diagnosticos y evita instalar cuando ocurre:

- sin conexion o timeout;
- GitHub no disponible;
- `update.json` inexistente o invalido;
- campos faltantes;
- `mandatory` invalido;
- `build` invalido;
- Release inexistente;
- asset APK inexistente;
- descarga incompleta;
- SHA-256 incorrecto;
- falta de permiso para instalar;
- error al abrir Package Installer.

Un error de consulta no bloquea TA. Un error durante una actualizacion
obligatoria valida mantiene al usuario en la pantalla de actualizacion, pero
nunca instala un APK no verificado.

## Publicar una nueva version

1. Actualizar `pubspec.yaml`, por ejemplo:

   ```yaml
   version: 1.0.1+2
   ```

2. Compilar el APK fuera de esta tarea.

3. Crear una GitHub Release publica en
   `charly-40/territorio-atlas-releases` con tag:

   ```text
   v1.0.1
   ```

4. Adjuntar el APK con el nombre exacto esperado, por ejemplo:

   ```text
   TerritorioAtlas.apk
   ```

5. Actualizar `update.json` en el repositorio publico:

   ```json
   {
     "version": "1.0.1",
     "build": 2,
     "mandatory": 0,
     "title": "Nueva version de Territorio Atlas",
     "message": "Nueva version disponible.",
     "releaseTag": "v1.0.1",
     "apkAsset": "TerritorioAtlas.apk"
   }
   ```

6. Usar `mandatory = 1` solo cuando el build anterior no deba continuar
   operando.

## Limitaciones conocidas

- La app inicia el instalador Android, pero la confirmacion final depende del
  Package Installer del sistema y del usuario.
- La validacion de integridad depende del `digest` publicado por GitHub para el
  asset de la Release.
- No se implemento un gestor complejo de descargas ni reintentos persistentes.
- No se modifica la version de `pubspec.yaml` automaticamente.
