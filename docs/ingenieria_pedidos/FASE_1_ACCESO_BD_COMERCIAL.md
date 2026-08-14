# Fase 1 - Acceso read-only a BD comercial y contexto comercial

Fecha: 2026-08-13

Alcance: inspeccion tecnica previa a implementacion. Este documento no autoriza
implementar motor de pedidos completo, precios, descuentos, promociones, combos,
impuestos ni persistencia de pedidos. No autoriza modificar `PED_CLIENTEENC` ni
`PED_CLIENTEDET`.

Estados permitidos: `[CONFIRMADO]`, `[DERIVADO]`, `[PROBABLE]`,
`[NO CONFIRMADO]`.

## 1. Principio de separacion

[CONFIRMADO] `atlas.db` y la base comercial FROID/FROG son bases diferentes.

[CONFIRMADO] `atlas.db` conserva datos propios de Territorio Atlas, incluyendo
la identidad o vinculo con clientes FROID mediante campos propios de TA.

[CONFIRMADO] La base comercial FROID/FROG sigue siendo la fuente de verdad para
catalogos, contexto comercial, portafolios, precios, descuentos, promociones,
combos, impuestos y sincronizacion CRS.

[DERIVADO] En Fase 1, TA debe abrir la BD comercial en modo solo lectura para
resolver contexto comercial. No debe copiar tablas comerciales a `atlas.db` ni
crear una version paralela del modelo comercial.

## 2. Estado actual del acceso SQLite de TA

[CONFIRMADO] TA usa `sqflite` como acceso SQLite principal.

[CONFIRMADO] `DatabaseHelper` es singleton y mantiene una unica conexion cacheada
para `atlas.db`.

[CONFIRMADO] La ruta de `atlas.db` se configura en `DatabaseHelper._initDB` con:

```text
getDatabasesPath()
join(dbPath, 'atlas.db')
openDatabase(path, version, onCreate, onUpgrade, onOpen)
```

[CONFIRMADO] `DatabaseHelper` ejecuta creacion, migraciones y reparacion de
esquema sobre `atlas.db`.

[CONFIRMADO] `DatabaseHelper.resetDatabase()` cierra la conexion cacheada y la
deja en `null`.

[CONFIRMADO] Los DAOs y servicios actuales acceden a `atlas.db` mediante
`DatabaseHelper.instance.database`.

Infraestructura SQLite observada:

- [CONFIRMADO] `lib/db/database_helper.dart`: propietario de `atlas.db`.
- [CONFIRMADO] `lib/dao/client_dao.dart`: DAO de clientes TA.
- [CONFIRMADO] `lib/dao/session_dao.dart`: DAO de sesiones TA.
- [CONFIRMADO] `lib/dao/point_dao.dart`: DAO de puntos GPS TA.
- [CONFIRMADO] `lib/dao/tracking_dao.dart`: DAO de seguimiento TA.
- [CONFIRMADO] `lib/db/change_log_repository.dart`: repositorio de bitacora TA.
- [CONFIRMADO] `lib/db/sales_history_repository.dart`: historial de ventas TA.
- [CONFIRMADO] `lib/db/daily_sales_repository.dart`: cache de ventas diaria TA.
- [CONFIRMADO] Servicios como `ClientService`, `SessionRepository`,
  `NearbyCustomerService`, `AnalyticsService` y otros consumen
  `DatabaseHelper`.

[CONFIRMADO] Existe acceso read-only a archivos SQLite externos en:

- `ErpZipImporter._processDb`: `openDatabase(dbPath, readOnly: true)`.
- `ErpZipImporter._processDailyDb`: `openDatabase(dbPath, readOnly: true)`.
- `PortableBackupService.validateBackupFile`: `openDatabase(file.path,
  readOnly: true, singleInstance: false)`.

[CONFIRMADO] Existe validacion tecnica reutilizable de SQLite en
`PortableBackupService`: validacion de encabezado `SQLite format 3`, apertura
read-only, `PRAGMA integrity_check`, lectura de tablas y cierre en `finally`.

[CONFIRMADO] Existe una clase Android nativa `AtlasReadOnlyDatabase` que abre
`atlas.db` con `SQLiteDatabase.OPEN_READONLY` para Android Auto.

[DERIVADO] TA ya tiene patrones utiles para abrir una segunda base SQLite en
lectura: apertura read-only, `singleInstance: false` para archivos externos,
validacion de encabezado/integridad, lectura de metadatos y cierre seguro.

[NO CONFIRMADO] No existe todavia una infraestructura dedicada y permanente para
mantener una segunda conexion comercial FROID separada de `DatabaseHelper`.

## 3. Referencias actuales a FROID/FROG en TA

[CONFIRMADO] TA ya importa datos desde respaldos o archivos ERP ubicados en:

```text
/storage/emulated/0/froid/backup/
```

[CONFIRMADO] `ErpScanner` busca archivos con extension `.db.zip` en esa carpeta.

[CONFIRMADO] `ErpZipImporter` puede leer `.zip` o `.db`, extraer una base a
temporal cuando viene comprimida, abrirla read-only y consultar `SYS_PARAMETROS`,
`CTE_CLIENTE`, `PED_CLIENTEENC` y `PED_CLIENTEDET` para importaciones actuales.

[CONFIRMADO] Esas rutas actuales son de importacion/copia de datos hacia TA, no
un acceso vivo y permanente a la BD comercial activa de FROID/FROG.

[DERIVADO] La Fase 1 debe reutilizar el conocimiento de ruta y permisos, pero no
debe reutilizar la estrategia de importar/copiar datos comerciales a `atlas.db`
para construir contexto comercial.

## 4. Evidencia FROID/FROG sobre apertura de BD operacional

[CONFIRMADO] FROID usa `FrSQLManager.getOperationalDb()` como punto de acceso a
la base operacional/comercial en multiples flujos.

[CONFIRMADO] `FrSQLManager.OpenOperationalDb(path, password)` recibe una ruta de
archivo, verifica que exista y llama `FrSQLInstance.open(path, password)`.

[CONFIRMADO] `FrSQLInstance.open` usa `SQLiteDatabase.openDatabase(path, null,
0x10)` y guarda la conexion en el campo `Db`.

[CONFIRMADO] `FrSQLManager.Close()` cierra `OperationalDb` y `SystemDb`.

[CONFIRMADO] `FrLoginHelper.conectarDB(FrRuta)` arma la ruta de BD operacional
como:

```text
basePath + File.separator + FrRuta.getDatabase()
```

[CONFIRMADO] El `basePath` proviene de:

- `FrPath.getOperationExternalPath()` si `FrRuta.getAlmacenamiento() == 1`.
- `FrPath.getLocalPath(context)` en caso contrario.

[CONFIRMADO] `FrRuta.getDatabase()` devuelve el campo `baseDeDatos`.

[CONFIRMADO] `FrRutaList` carga `baseDeDatos` desde la columna
`SYSINS_BASEDEDATOS`.

[CONFIRMADO] `FrRuta.getPasswordDataBase()` devuelve cadena vacia en la version
analizada.

[CONFIRMADO] `FrPath` usa la carpeta `froid` como carpeta de aplicacion para
rutas externas.

[DERIVADO] La BD comercial activa que TA necesita leer probablemente se
identifica por el mismo nombre almacenado como `SYSINS_BASEDEDATOS` y se ubica
en el directorio FROID operacional elegido por la ruta.

[NO CONFIRMADO] No esta confirmado aun, desde TA en dispositivo real, cual es la
ruta absoluta final de la BD comercial activa para cada instalacion.

[NO CONFIRMADO] No esta confirmado si la BD activa siempre esta en almacenamiento
externo visible, en `getFilesDir()` privado de FROID, en
`Android/data/<paquete FROID>/...`, o cambia por configuracion de ruta.

## 5. Como se localizaria la BD comercial FROID

La localizacion debe ser por etapas y con confirmacion explicita antes de
implementar.

### 5.1 Entrada configurable

[DERIVADO] La opcion mas segura para Fase 1 es que TA reciba una ruta absoluta
configurada o seleccionada por el usuario/administrador hacia la BD comercial.

[DERIVADO] Esa ruta debe validarse antes de abrirse como BD comercial:

- existe archivo;
- encabezado SQLite valido;
- apertura read-only exitosa;
- `PRAGMA integrity_check = ok`;
- tablas minimas de contexto presentes;
- no se intenta crear, reparar, migrar ni escribir.

### 5.2 Descubrimiento asistido

[DERIVADO] TA puede ofrecer descubrimiento asistido en ubicaciones conocidas,
sin copiar:

```text
/storage/emulated/0/froid/
/storage/emulated/0/froid/backup/
/storage/emulated/0/Android/data/<paquete FROID>/files/froid/
getExternalFilesDir equivalente si Android lo permite
```

[CONFIRMADO] TA ya escanea `/storage/emulated/0/froid/backup/` para archivos
`.db.zip`.

[PROBABLE] La carpeta operacional externa de FROID puede estar bajo una carpeta
`froid` en almacenamiento externo, porque `FrPath.combineAppPath` agrega
`/froid`.

[NO CONFIRMADO] El paquete Android exacto de FROID instalado en el dispositivo y
la ruta accesible por TA no estan confirmados.

### 5.3 Derivacion desde respaldo

[DERIVADO] Si solo existe respaldo `.db.zip`, TA puede usarlo para inspeccion o
comparacion historica, pero eso no cumple el objetivo de leer la misma BD activa
que mantiene FROID.

[CONFIRMADO] Esta fase requiere acceso directo read-only a la BD comercial para
contexto, no importacion a `atlas.db`.

## 6. Acceso sin copiar fisicamente la base

[CONFIRMADO] `sqflite.openDatabase(path, readOnly: true)` puede abrir un archivo
SQLite por ruta cuando Android permite acceder a ese archivo.

[CONFIRMADO] TA ya usa `openDatabase(..., readOnly: true)` para bases externas
de importacion.

[DERIVADO] Si la BD comercial esta en almacenamiento compartido o en una ruta
accesible por permisos, TA puede consultarla directamente sin copiarla.

[NO CONFIRMADO] Si la BD comercial esta dentro del sandbox privado de FROID
(`/data/data/...` o `getFilesDir()` privado), otra aplicacion Android no puede
leerla directamente en dispositivos no rooteados sin mecanismo de exportacion,
ContentProvider, SAF, respaldo compartido o colaboracion explicita de FROID.

## 7. Restricciones Android a considerar

[CONFIRMADO] TA declara `READ_EXTERNAL_STORAGE`, `WRITE_EXTERNAL_STORAGE` con
`maxSdkVersion=28`, `MANAGE_EXTERNAL_STORAGE` y
`requestLegacyExternalStorage=true`.

[CONFIRMADO] TA usa `permission_handler` y abre ajustes de
`MANAGE_APP_ALL_FILES_ACCESS_PERMISSION` / `MANAGE_ALL_FILES_ACCESS_PERMISSION`
en la pantalla de importacion ERP.

[DERIVADO] En Android moderno, el acceso directo por ruta a almacenamiento
compartido depende de permisos, version de Android, politica de instalacion y
ubicacion concreta del archivo.

[DERIVADO] `MANAGE_EXTERNAL_STORAGE` puede permitir leer rutas compartidas como
`/storage/emulated/0/froid/...`, pero no elimina el aislamiento entre apps para
archivos privados internos de FROID.

[DERIVADO] Para una BD activa con WAL, leer solo el archivo principal `.db` puede
dar una vista incompleta si existen cambios pendientes en `-wal`.

[NO CONFIRMADO] No esta confirmado si la BD comercial usa WAL en equipos reales,
si FROID mantiene conexiones abiertas durante la jornada, o si el archivo queda
bloqueado mientras FROID sincroniza.

## 8. Infraestructura reutilizable

Puede reutilizarse:

- [CONFIRMADO] Dependencia `sqflite`.
- [CONFIRMADO] Dependencia `path`.
- [CONFIRMADO] Dependencia `path_provider`.
- [CONFIRMADO] Dependencia `permission_handler`.
- [CONFIRMADO] Dependencia `file_picker` para seleccion manual.
- [CONFIRMADO] Patron `openDatabase(path, readOnly: true)`.
- [CONFIRMADO] Patron `singleInstance: false` para abrir archivos externos sin
  interferir con el singleton `atlas.db`.
- [CONFIRMADO] Validacion de encabezado SQLite, `PRAGMA integrity_check` y
  listado de tablas desde `PortableBackupService`.
- [CONFIRMADO] Scanner de carpeta FROID desde `ErpScanner`.
- [CONFIRMADO] Solicitud de permiso de almacenamiento desde `ErpSelectorScreen`.

No debe reutilizarse como esta:

- [CONFIRMADO] `DatabaseHelper` como propietario de la BD comercial, porque esta
  acoplado a `atlas.db`, migraciones y reparacion de esquema TA.
- [CONFIRMADO] Importadores ERP como fuente del contexto comercial vivo, porque
  extraen/importan datos y no mantienen conexion directa a la BD comercial.
- [CONFIRMADO] Ninguna ruta que copie tablas comerciales a `atlas.db`.

## 9. Infraestructura nueva necesaria

[DERIVADO] Se requiere un modulo nuevo de documentacion/implementacion futura
para acceso comercial read-only separado:

```text
CommercialDatabaseLocator
  descubre o recibe ruta candidata
  valida existencia/acceso
  no abre atlas.db

CommercialDatabaseValidator
  valida SQLite header
  ejecuta PRAGMA integrity_check
  confirma tablas minimas
  confirma columnas minimas para contexto

CommercialReadOnlyConnection
  abre openDatabase(path, readOnly: true, singleInstance: false)
  expone solo rawQuery/query de lectura
  no expone execute/insert/update/delete
  cierra conexion en finally/dispose

CommercialDataAccess
  consultas read-only por contrato comercial

CommercialContextResolver
  transforma cliente+direccion en CommercialContext
```

[DERIVADO] `CommercialReadOnlyConnection` no debe compartir estado con
`DatabaseHelper._database`.

[DERIVADO] Debe existir una politica de errores especifica: BD no encontrada,
permiso denegado, archivo no SQLite, esquema incompatible, columna faltante,
cliente/direccion no encontrado, contexto incompleto y BD ocupada/bloqueada.

## 10. Contrato propuesto de CommercialDataAccess

Alcance de Fase 1:

- [CONFIRMADO] Solo lectura.
- [CONFIRMADO] Sin `INSERT`, `UPDATE`, `DELETE`, `ALTER`, `CREATE`, `DROP`,
  `VACUUM`, migraciones ni reparaciones.
- [CONFIRMADO] Sin acceso a `PED_CLIENTEENC` ni `PED_CLIENTEDET` para escritura.
- [DERIVADO] Consultas minimas para resolver contexto comercial desde
  `CTE_CLIENTE`, parametros/ruta/UDN y tablas fiscales de cliente si aplican.

Contrato conceptual:

```text
CommercialDataAccess
  validateCommercialDatabase(path) -> CommercialDatabaseValidation
  openReadOnly(path) -> CommercialReadOnlySession
  close()

  getClientAddress(
    CTECLI_CODIGO_K,
    CTEDIR_CODIGO_K
  ) -> CommercialClientAddressRow?

  getSystemParameters() -> CommercialSystemParameters?

  getClientTaxes(
    CTECLI_CODIGO_K,
    CTEDIR_CODIGO_K
  ) -> List<CommercialClientTaxRow>

  tableExists(tableName) -> bool
  columnExists(tableName, columnName) -> bool
```

Consultas diferidas fuera de Fase 1:

- [CONFIRMADO] `PRO_PORTAFOLIO`
- [CONFIRMADO] `PRO_PRODUCTO`
- [CONFIRMADO] `PRO_MULTIPLO`
- [CONFIRMADO] `VTA_PRECIODET`
- [CONFIRMADO] `VTA_DESCUENTOS`
- [CONFIRMADO] `VTA_DSCDETPRO`
- [CONFIRMADO] `VTA_DSCDLP`
- [CONFIRMADO] `VTA_COMBOS`
- [CONFIRMADO] `VTA_FILTROS_COMBOS`
- [CONFIRMADO] `VTA_PROMOCIONES`
- [CONFIRMADO] `VTA_FILTROSPROMO`

[DERIVADO] Estas tablas deben validarse como disponibles en la BD comercial,
pero sus consultas funcionales no deben implementarse hasta las fases de
producto, precio, descuentos, combos y promociones.

## 11. Contrato propuesto de CommercialContextResolver

Entrada conceptual:

```text
CommercialContextInput
  atlasClientId opcional
  CTECLI_CODIGO_K
  CTEDIR_CODIGO_K
  fechaOperacion
  fechaEntrega opcional
  rutaTa opcional
  frecuenciaTa opcional
```

Salida conceptual:

```text
CommercialContext
  clientKey: CTECLI_CODIGO_K
  addressKey: CTEDIR_CODIGO_K
  deliveryAddressKey: CTEDIR_CODIGO_ENT
  priceListKey: VTAPRL_CODIGO_K
  portfolioKey: CFGPTF_CODIGO_K
  primaryPortfolioKey: CFGPTF_CODIGO_K_PRI
  routeKey
  udnKey
  udnRegionKey
  creditDays
  creditStatus
  creditLimit
  channelKey
  subchannelKey
  taxRegimeKey
  packageKey
  patternKey
  discountsBeforeTaxesFlag: CTECLI_DSCANTIMP
  iepsBreakdownFlag: CTECLI_DESGLOSAIEPS
  ivaFronteraFlag si esta disponible
  rawClientFieldsForFutureFilters
  rawAddressFieldsForFutureFilters
```

Responsabilidades:

- [CONFIRMADO] Resolver contexto desde BD comercial, no desde `atlas.db`.
- [CONFIRMADO] Buscar cliente por `CTECLI_CODIGO_K + CTEDIR_CODIGO_K`.
- [CONFIRMADO] Devolver lista, portafolio, credito y flags comerciales
  asociados al registro comercial.
- [DERIVADO] Conservar un bloque de campos crudos de cliente/direccion para
  futuros filtros de descuentos/promociones, sin interpretarlos todavia como
  reglas.
- [DERIVADO] Validar que la seleccion TA y la fila comercial correspondan a la
  misma identidad antes de permitir fases posteriores.

No responsabilidades:

- [CONFIRMADO] No listar productos pedibles.
- [CONFIRMADO] No calcular precios.
- [CONFIRMADO] No calcular descuentos, promociones, combos ni impuestos.
- [CONFIRMADO] No persistir pedidos.
- [CONFIRMADO] No modificar `PED_CLIENTEENC` ni `PED_CLIENTEDET`.

## 12. Flujo Fase 1

```text
atlas.db / identificacion cliente TA
        |
        v
clients.external_id + clients.external_branch_id
        |
        v
cliente + direccion
CTECLI_CODIGO_K + CTEDIR_CODIGO_K
        |
        v
CommercialDatabaseLocator
        |
        v
CommercialDataAccess read-only
        |
        v
CTE_CLIENTE
        |
        v
CommercialContextResolver
        |
        v
CommercialContext
```

[CONFIRMADO] `clients.external_id` y `clients.external_branch_id` existen en
`atlas.db` para identidad ERP/FROID.

[DERIVADO] `clients.external_id` debe mapear a `CTECLI_CODIGO_K`.

[DERIVADO] `clients.external_branch_id` debe mapear a `CTEDIR_CODIGO_K`.

[CONFIRMADO] El contexto comercial debe salir de `CTE_CLIENTE` y tablas
comerciales relacionadas, no de campos visuales de `clients`.

## 13. Tablas y campos necesarios para contexto

### 13.1 Desde `atlas.db`

Tabla `clients`:

- [CONFIRMADO] `id`
- [CONFIRMADO] `external_id`
- [CONFIRMADO] `external_branch_id`
- [CONFIRMADO] campos visuales como nombre, ruta, frecuencia, latitud y longitud
  existen para TA.

Uso permitido:

- [CONFIRMADO] Identificar el cliente seleccionado por TA.
- [DERIVADO] Obtener `CTECLI_CODIGO_K` y `CTEDIR_CODIGO_K` para consultar la BD
  comercial.

Uso no permitido:

- [CONFIRMADO] Reconstruir lista, portafolio, credito, impuestos, descuentos o
  condiciones comerciales desde `atlas.db`.

### 13.2 Desde BD comercial FROID/FROG

Tabla `CTE_CLIENTE`:

- [CONFIRMADO] `CTECLI_CODIGO_K`
- [CONFIRMADO] `CTEDIR_CODIGO_K`
- [CONFIRMADO] `CTEDIR_CODIGO_ENT`
- [CONFIRMADO] `VTAPRL_CODIGO_K`
- [CONFIRMADO] `CFGPTF_CODIGO_K`
- [CONFIRMADO] `CFGPTF_CODIGO_K_PRI`
- [CONFIRMADO] dias/estado/limite de credito se cargan desde cliente.
- [CONFIRMADO] canal, subcanal, regimen, paquete y patron existen en el contexto
  comercial investigado.
- [CONFIRMADO] `CTECLI_DSCANTIMP`
- [CONFIRMADO] `CTECLI_DESGLOSAIEPS`

Tabla `SYS_PARAMETROS`:

- [CONFIRMADO] TA ya consulta `VTARUT_CODIGO_K` desde `SYS_PARAMETROS` durante
  importacion ERP.
- [DERIVADO] Puede aportar ruta operacional cuando no venga resuelta desde TA o
  desde configuracion FROID.

Rutas/UDN:

- [CONFIRMADO] FROID carga `SYSINS_BASEDEDATOS` y `SYSUDN_CODIGO_K` en
  informacion de ruta.
- [CONFIRMADO] Ruta, UDN y region UDN se usan en descuentos/filtros.
- [NO CONFIRMADO] Origen final exacto de region UDN para Fase 1 en BD real.

Impuestos de cliente:

- [CONFIRMADO] `CTE_IMPUESTO` se consulta por `CTECLI_CODIGO_K` en la evidencia
  de FROID.
- [DERIVADO] Fase 1 puede validar/cargar impuestos de cliente como parte de
  datos fiscales preparatorios, sin calcular impuestos.
- [NO CONFIRMADO] Relacion final con `CTEDIR_CODIGO_K` y significado completo de
  columnas fiscales.

## 14. Validacion minima de BD comercial

[DERIVADO] Antes de resolver contexto, la BD candidata debe cumplir:

- archivo existe;
- encabezado SQLite valido;
- apertura read-only exitosa;
- `PRAGMA integrity_check` devuelve `ok`;
- tabla `CTE_CLIENTE` existe;
- columnas `CTECLI_CODIGO_K` y `CTEDIR_CODIGO_K` existen;
- columnas de contexto comercial necesarias existen o quedan reportadas como
  faltantes;
- si se consulta `CTE_IMPUESTO`, la tabla existe o se marca como no disponible
  sin intentar calcular impuestos.

[DERIVADO] La validacion no debe crear tablas, migrar, reparar ni ejecutar
sentencias de escritura.

## 15. Riesgos tecnicos

- [CONFIRMADO] `DatabaseHelper` esta acoplado a `atlas.db`; usarlo para FROID
  podria ejecutar migraciones o reparaciones indebidas.
- [DERIVADO] Abrir con `singleInstance` por defecto podria mezclar cache de
  conexiones si se reutiliza una ruta dinamica; para archivos comerciales
  externos conviene `singleInstance: false`.
- [DERIVADO] Si FROID escribe mientras TA lee, puede haber errores de bloqueo o
  una vista de datos en transicion.
- [DERIVADO] Si la BD usa WAL y TA no ve `-wal`/`-shm`, la lectura directa del
  archivo principal puede quedar desactualizada.
- [DERIVADO] Si TA consulta un respaldo y no la BD activa, el contexto puede no
  corresponder a la base comercial diaria vigente.
- [NO CONFIRMADO] No esta comprobado en dispositivo real que TA pueda abrir la
  BD comercial activa sin copiarla.
- [NO CONFIRMADO] No esta comprobado que el nombre encontrado en
  `SYSINS_BASEDEDATOS` sea accesible desde TA en todos los equipos.

## 16. Preguntas pendientes

- [NO CONFIRMADO] Cual es la ruta absoluta real de la BD comercial activa en el
  dispositivo objetivo.
- [NO CONFIRMADO] Cual es el nombre real de archivo para cada ruta/vendedor y si
  coincide con `SYSINS_BASEDEDATOS`.
- [NO CONFIRMADO] Cual es el paquete Android real de FROID/FROG instalado.
- [NO CONFIRMADO] Si la BD activa esta en almacenamiento compartido, externo,
  `Android/data`, o sandbox privado.
- [NO CONFIRMADO] Si el dispositivo objetivo concede `MANAGE_EXTERNAL_STORAGE`
  a TA en distribucion real.
- [NO CONFIRMADO] Si FROID usa WAL en produccion y si los archivos `-wal` y
  `-shm` son accesibles junto al `.db`.
- [NO CONFIRMADO] Si FROID mantiene la BD abierta durante captura/sync y que
  errores produce una segunda conexion read-only concurrente.
- [NO CONFIRMADO] Si `CTE_CLIENTE` contiene todos los campos de contexto en las
  bases reales disponibles o hay variaciones por version.
- [NO CONFIRMADO] Como obtener region UDN con evidencia directa en BD real.
- [NO CONFIRMADO] Si `CTE_IMPUESTO` debe cargarse en Fase 1 o solo validarse
  como tabla disponible para fases posteriores.

## 17. Que debe implementarse primero si se aprueba Fase 1

1. [DERIVADO] `CommercialDatabaseLocator` read-only con seleccion manual de ruta
   y scanner no destructivo de candidatos.
2. [DERIVADO] `CommercialDatabaseValidator` reutilizando validacion SQLite:
   encabezado, `PRAGMA integrity_check`, tablas y columnas minimas.
3. [DERIVADO] `CommercialReadOnlyConnection` separado de `DatabaseHelper`, con
   `openDatabase(path, readOnly: true, singleInstance: false)` y cierre seguro.
4. [DERIVADO] `CommercialDataAccess.getClientAddress(...)` como primera consulta
   real contra `CTE_CLIENTE`.
5. [DERIVADO] `CommercialContextResolver.resolve(...)` para producir
   `CommercialContext` minimo desde `CTE_CLIENTE` y parametros disponibles.
6. [DERIVADO] Pantalla o diagnostico tecnico de validacion que muestre si la BD
   comercial fue encontrada, abierta y si el cliente/direccion TA resuelve
   contexto.

[CONFIRMADO] En esta primera implementacion futura no deben existir consultas ni
calculos de precios, descuentos, promociones, combos, impuestos de linea ni
persistencia de pedidos.

