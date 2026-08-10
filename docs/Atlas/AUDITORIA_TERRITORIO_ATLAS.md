# Auditoria tecnica total - Territorio Atlas

Este documento es una radiografia operativa del proyecto `Territorio Atlas`, tomada desde el codigo fuente presente en este repositorio. No describe intenciones externas: cuando algo se afirma, sale de archivos, imports, funciones, consultas SQLite o dependencias vistas en el codigo. Cuando algo no puede deducirse completamente, se marca como limitacion.

Limitaciones de verificacion: `flutter analyze` y `dart analyze lib test` no terminaron dentro de 300 s y 180 s respectivamente. La auditoria se basa en lectura estatica recursiva del codigo, busqueda de imports, funciones, navegacion, acceso a archivos, red y SQLite.

---

## 1. Resumen ejecutivo

Territorio Atlas es una app Flutter de operacion territorial/comercial. Sus nucleos reales son:

- Gestion de clientes y rutas: `clients`, `route`, `frequency`, `route_order`, coordenadas y recursos comerciales.
- Mapa operativo: `lib/screens/map_screen.dart`, `lib/controllers/map_screen_controller.dart`, `lib/controllers/map_controller.dart`, `lib/map/local_tile_provider.dart`.
- Seguimiento GPS y sesiones: `sessions`, `points`, `session_visits`, `daily_route_tracking`.
- Importacion ERP/Excel/CSV/ZIP/DB: `lib/import/*`, `lib/services/sales_import_service.dart`.
- Historial comercial y recomendaciones: `sales_history`, `daily_sales_cache`, `lib/services/recommendation_service.dart`.
- Catalogo y promociones remotas con cache local: `lib/services/product_catalog_service.dart`, `lib/services/promotions/promotion_repository.dart`.
- Licenciamiento remoto/local: `lib/license/*`, `atlas-license-manager/*`.
- Bitacora/auditoria/exportaciones: `change_log`, `lib/db/change_log_repository.dart`, `lib/export/*`.

La arquitectura no es MVC puro ni Clean Architecture estricta. Es una mezcla pragmatica:

- UI en `screens/` y `widgets/`.
- Estado de pantalla en `controllers/` usando `ChangeNotifier`.
- Navegacion/dialogos en varios `*_coordinator.dart`.
- Acceso SQLite directo en `dao/`, `db/`, y tambien en varios `services/` y algunas `screens/`.
- Logica comercial en `services/`.
- Modelos simples en `models/`.

Riesgo principal: `DatabaseHelper`, `ClientService`, `RecommendationService`, `MapControllerLogic`, `MapScreenController`, `PromotionOpportunityEngine` y `SalesImportService` son puntos de alto impacto. Cambios ahi pueden afectar muchas pantallas.

---

## 2. Arquitectura general

### Flujo principal de ejecucion

```text
lib/main.dart
  -> initializeDateFormatting('es')
  -> RestartWidget
  -> App
      -> MaterialApp
      -> AppTheme.lightTheme
      -> LicenseGate
          -> LicenseService.getStatusWithRefresh()
              -> LicenseRepository.fetchLicense()
              -> LicenseCache
              -> DeviceIdService.generate()
          -> LicenseScreen | LicenseBlockedScreen | SplashScreen
              -> SplashScreen
                  -> video assets/video/splash.mp4
                  -> DashboardScreen
```

Archivos exactos:

- `lib/main.dart`: funcion `main()`.
- `lib/app/app.dart`: clase `App`, constante `licenseUrl`, `build()`.
- `lib/utils/restart_widget.dart`: `RestartWidget.restartApp()`.
- `lib/license/license_gate.dart`: `_checkLicense()`, decide pantalla.
- `lib/screens/splash_screen.dart`: `_initializeVideo()`, `_navigateToDashboard()`.
- `lib/screens/dashboard_screen.dart`: menu principal.

### Patron arquitectonico observado

```text
UI Screen
  -> Controller ChangeNotifier
      -> Coordinator para navegacion/dialogos
      -> Service/Repository/DAO
          -> DatabaseHelper / HTTP / Filesystem / SharedPreferences
  -> Widgets reutilizables
```

Ejemplos reales:

```text
DashboardScreen
  -> DashboardController
      -> DashboardCoordinator
          -> MapScreen / ClientsOrderedScreen / AuditScreen / HistoryScreen / BitacoraScreen / ErpSelectorScreen
      -> ChangeLogRepository.getTodayStats()
      -> SalesImportService.import*
```

```text
MapScreen
  -> MapScreenController
      -> MapControllerLogic
          -> ClientRepository -> ClientDao -> DatabaseHelper -> clients
          -> SessionRepository -> SessionDao/PointDao -> sessions/points/session_visits
          -> FollowModeService -> DailyTrackingService -> TrackingDao -> daily_route_tracking
      -> MapScreenInteractor
          -> ClientService.updateClient()
          -> OfflineMapService.downloadRouteMap()
      -> MapScreenCoordinator
          -> AddClientScreen / EditClientScreen / dialogs
```

```text
RecommendationsPage
  -> DatabaseHelper rawQuery clients.external_id
  -> RecommendationService.getSuggestedOrder(externalId)
      -> sales_history
      -> NearbyCustomerService
      -> CommercialRulesService
      -> ProductNameService
  -> CommercialCart
  -> OrderSummaryPage
      -> PromotionRepository.loadPromotions()
      -> ProductCatalogService.loadCatalogMap()
      -> PromotionOpportunityEngine.evaluate()
```

### Manejo de estado

Se usa `ChangeNotifier` manual. No hay Provider/Riverpod/Bloc en `pubspec.yaml`.

Controladores `ChangeNotifier`:

- `AddClientController`
- `AuditController`
- `BitacoraController`
- `ClientsOrderedController`
- `DashboardController`
- `EditClientController`
- `HistoryController`
- `LicenseController`
- `MapControllerLogic`
- `MapScreenController`
- `MapScreenViewState`
- `ReplayController`

La UI escucha con `AnimatedBuilder`, `addListener()` o callbacks propios. Ejemplo: `MapScreen` usa `AnimatedBuilder(animation: _controller, ...)`.

### Dependencias criticas de `pubspec.yaml`

- `flutter_map`, `flutter_map_marker_cluster`, `latlong2`: mapa y geografia.
- `geolocator`, `permission_handler`: GPS/permisos.
- `sqflite`, `path`, `path_provider`: base local y archivos.
- `archive`: descompresion ZIP ERP.
- `http`: licencias, catalogo, promociones, tiles offline.
- `file_picker`, `spreadsheet_decoder`, `excel`: import/export.
- `shared_preferences`: cache de licencia.
- `share_plus`, `open_filex`: compartir/abrir exportaciones.
- `video_player`: splash.
- `device_info_plus`, `crypto`: huella de dispositivo/licencia.

---

## 3. Mapa maestro del sistema

```text
Territorio Atlas
├─ Entrada
│  ├─ lib/main.dart
│  └─ lib/app/app.dart
├─ Licencia
│  ├─ lib/license/license_gate.dart
│  ├─ lib/license/license_service.dart
│  ├─ lib/license/license_repository.dart
│  ├─ lib/license/license_cache.dart
│  ├─ lib/license/device_id_service.dart
│  ├─ lib/license/license_screen.dart
│  └─ lib/license/license_blocked_screen.dart
├─ UI pantallas
│  ├─ dashboard_screen.dart
│  ├─ map_screen.dart
│  ├─ add_client_screen.dart
│  ├─ edit_client_screen.dart
│  ├─ clients_ordered_screen.dart
│  ├─ history_screen.dart
│  ├─ replay_screen.dart
│  ├─ audit_screen.dart
│  ├─ bitacora_screen.dart
│  ├─ imports_screen.dart
│  ├─ catalog_screen.dart
│  ├─ insights_page.dart
│  ├─ recommendations_page.dart
│  └─ order_summary_page.dart
├─ Controladores
│  ├─ *_controller.dart
│  ├─ *_coordinator.dart
│  ├─ map_controller.dart
│  ├─ map_screen_controller.dart
│  ├─ map_screen_interactor.dart
│  └─ map_screen_view_state.dart
├─ Datos SQLite
│  ├─ db/database_helper.dart
│  ├─ db/change_log_repository.dart
│  ├─ db/sales_history_repository.dart
│  ├─ db/daily_sales_repository.dart
│  └─ dao/*.dart
├─ Servicios comerciales
│  ├─ client_service.dart
│  ├─ recommendation_service.dart
│  ├─ territory_intelligence_service.dart
│  ├─ commercial_rules_service.dart
│  ├─ commercial_cart.dart
│  ├─ product_catalog_service.dart
│  ├─ product_catalog_repository.dart
│  ├─ promotion_parser.dart
│  ├─ promotion_scenario_evaluator.dart
│  └─ services/promotions/*.dart
├─ Mapa/ruta/GPS
│  ├─ map/local_tile_provider.dart
│  ├─ offline_map_service.dart
│  ├─ tile_download_service.dart
│  ├─ tile_math_service.dart
│  ├─ follow_mode_service.dart
│  ├─ guide_service.dart
│  ├─ route_optimizer_service.dart
│  └─ daily_tracking_service.dart
├─ Import/export
│  ├─ import/import_helper.dart
│  ├─ import/erp_zip_importer.dart
│  ├─ import/erp_scanner.dart
│  ├─ import/erp_selector_screen.dart
│  ├─ import/datasources/erp_sqlite_client_data_source.dart
│  ├─ export/export_helper.dart
│  └─ export/bitacora_exporter.dart
├─ Modelos
│  ├─ visit_context.dart
│  ├─ recommendation_item.dart
│  ├─ commercial_insight.dart
│  ├─ customer_insight.dart
│  ├─ customer_opportunity.dart
│  └─ models/promotions/*.dart
├─ Widgets
│  ├─ client_info_panel.dart
│  ├─ client_marker_layer.dart
│  ├─ map_app_bar.dart
│  ├─ map_action_buttons.dart
│  ├─ map_route_selector.dart
│  ├─ map_move_mode_banner.dart
│  ├─ license_banner.dart
│  ├─ dashboard_button_grid.dart
│  └─ commercial_insight_card.dart
├─ Plataforma Flutter
│  ├─ android/
│  ├─ ios/
│  ├─ web/
│  ├─ windows/
│  ├─ linux/
│  └─ macos/
├─ Assets
│  ├─ assets/app_icon.png
│  └─ assets/video/splash.mp4
└─ Herramienta auxiliar
   └─ atlas-license-manager/
```

---

## 4. Mapa completo de archivos

Importancia: ALTA = tocar rompe funciones centrales; MEDIA = afecta una pantalla/flujo; BAJA = modelos/utilidades simples o generado.

| Archivo | Funcion real | Importancia | Quien lo usa | Que rompe si se modifica |
|---|---|---:|---|---|
| `lib/main.dart` | Entrada, inicializa formato fecha `es`, monta `RestartWidget(child: App())`. | ALTA | Flutter runtime | Toda la app no inicia. |
| `lib/app/app.dart` | Crea `MaterialApp`, tema, `LicenseGate`, URL de licencias. | ALTA | `main.dart` | Licenciamiento/entrada global. |
| `lib/theme/app_theme.dart` | Tema claro global. | MEDIA | `App` | Apariencia general. |
| `lib/utils/restart_widget.dart` | Reinicio visual de app con `restartApp`. | MEDIA | `main.dart`, `HistoryScreen` | Restauracion/reinicio tras backup. |
| `lib/db/database_helper.dart` | Crea/migra/repara `atlas.db`, version 13. | ALTA | Todos los DAO/repositorios/servicios DB | Integridad de toda SQLite. |
| `lib/dao/client_dao.dart` | Lectura/borrado basico de `clients`. | ALTA | audit, clients ordered, repositories, exports | Listados, auditoria, exportacion. |
| `lib/dao/session_dao.dart` | CRUD sesiones, visitas y export session. | ALTA | mapa, historial, replay, guia | Seguimiento, historial, orden real. |
| `lib/dao/point_dao.dart` | Inserta/lee puntos GPS. | ALTA | mapa, replay, exportacion | Recorridos y archivos CSV/KML/GPX. |
| `lib/dao/tracking_dao.dart` | Marca clientes visitados por dia/frecuencia. | ALTA | `DailyTrackingService`, follow mode | Visitas diarias. |
| `lib/db/change_log_repository.dart` | Inserta/consulta/agrupa bitacora y stats. | ALTA | ClientService, dashboard, bitacora | Auditoria y estadisticas. |
| `lib/db/sales_history_repository.dart` | Reemplaza historial completo o por mes. | ALTA | `SalesImportService` | Recomendaciones e insights. |
| `lib/db/daily_sales_repository.dart` | Cache de ventas diarias. | MEDIA | `SalesImportService` | Importacion diaria/cache. |
| `lib/services/client_service.dart` | Alta, baja, edicion, importacion, reordenamiento, bitacora. | ALTA | add/edit/map/clients/import | Clientes, orden, bitacora, integridad. |
| `lib/services/client_repository.dart` | Wrapper simple sobre `ClientDao`. | MEDIA | `MapControllerLogic`, `MapScreenInteractor` | Carga de clientes en mapa. |
| `lib/services/session_repository.dart` | Wrapper sobre `SessionDao`/`PointDao`. | ALTA | mapa/follow/guide | Sesiones, puntos, visitas. |
| `lib/controllers/map_controller.dart` | Estado/logica del mapa, GPS, follow, sesiones, contexto visita. | ALTA | `MapScreenController` | Mapa, seguimiento, registro GPS. |
| `lib/controllers/map_screen_controller.dart` | Orquesta mapa, GPS stream, UI actions, mover cliente, stop/start. | ALTA | `MapScreen` | Flujo principal de mapa. |
| `lib/controllers/map_screen_interactor.dart` | Puente entre mapa y servicios/DB. | ALTA | `MapScreenController` | Mover clientes, mapas offline, orden real. |
| `lib/controllers/map_screen_coordinator.dart` | Dialogos/navegacion del mapa. | MEDIA | `MapScreenController` | Editar/agregar cliente desde mapa. |
| `lib/controllers/map_screen_view_state.dart` | Estado visual: rutas, sesiones, descarga, modo mover. | MEDIA | `MapScreenController` | UI de mapa. |
| `lib/screens/map_screen.dart` | Pantalla mapa, `FlutterMap`, marcadores, acciones, modo edicion/seguimiento. | ALTA | Dashboard, clients, widgets | Experiencia central de ruta. |
| `lib/map/local_tile_provider.dart` | Tile provider: intenta tile local y fallback red. | ALTA | `MapScreen`, `ReplayScreen` indirecto en mapa local | Mapas offline/online. |
| `lib/services/offline_map_service.dart` | Descarga tiles por bounding box de clientes de ruta. | MEDIA | `MapScreenInteractor` | Descarga mapas offline. |
| `lib/services/tile_download_service.dart` | Descarga/lee tiles OSM en `offline_tiles`. | MEDIA | `OfflineMapService`, `LocalTileProvider` | Tiles offline. |
| `lib/services/tile_math_service.dart` | Conversion lat/lng a tiles XYZ. | MEDIA | descarga offline | Cobertura de mapa. |
| `lib/services/follow_mode_service.dart` | Detecta cercania a cliente y registra visitas. | ALTA | `MapControllerLogic` | Seguimiento automatico. |
| `lib/services/daily_tracking_service.dart` | Marca/lee/limpia visitados de hoy. | ALTA | follow, mapa | Estado diario de visitas. |
| `lib/services/guide_service.dart` | Construye polilineas de sesiones pasadas. | MEDIA | `MapControllerLogic` | Guias visuales. |
| `lib/services/route_optimizer_service.dart` | Genera orden logico con eje principal y 2-opt. | ALTA | `ClientsOrderedController` | Ordenamiento de ruta. |
| `lib/screens/dashboard_screen.dart` | Hub principal. | ALTA | Splash, license coordinator | Acceso a funcionalidades. |
| `lib/controllers/dashboard_controller.dart` | Stats y navegacion dashboard; importaciones ventas. | ALTA | Dashboard/Imports | Menus, importaciones, stats. |
| `lib/controllers/dashboard_coordinator.dart` | Navega a mapa, clientes, auditoria, historial, bitacora, ERP. | MEDIA | DashboardController | Rutas de navegacion. |
| `lib/screens/clients_ordered_screen.dart` | Lista/reordena/exporta/borra/genera ruta. | ALTA | Dashboard, MapAppBar | Orden operativo de clientes. |
| `lib/controllers/clients_ordered_controller.dart` | Filtros, reorder, delete, generateLogicalRoute. | ALTA | ClientsOrderedScreen | Orden/ruta/frecuencia. |
| `lib/controllers/clients_ordered_coordinator.dart` | Dialogos/export/navegacion desde lista. | MEDIA | ClientsOrderedScreen | Acciones cliente/export. |
| `lib/screens/add_client_screen.dart` | UI alta cliente desde mapa. | ALTA | MapScreenCoordinator | Creacion de clientes. |
| `lib/controllers/add_client_controller.dart` | Validacion/guardado alta, rutas disponibles. | ALTA | AddClientScreen | Alta/orden inicial. |
| `lib/controllers/add_client_coordinator.dart` | Confirmacion descartar/salir. | BAJA | AddClientScreen | Dialogo de salida. |
| `lib/screens/edit_client_screen.dart` | UI edicion/borrado cliente. | ALTA | Mapa, auditoria, lista, panel | Edicion clientes. |
| `lib/controllers/edit_client_controller.dart` | Carga/guarda/borra cliente. | ALTA | EditClientScreen | Persistencia de cambios. |
| `lib/controllers/edit_client_coordinator.dart` | Confirmacion borrado. | BAJA | EditClientScreen | Dialogo de borrado. |
| `lib/screens/audit_screen.dart` | Lista clientes con problemas. | MEDIA | Dashboard/MapAppBar | Auditoria visual. |
| `lib/controllers/audit_controller.dart` | Filtra clientes sin id/frecuencia/orden. | MEDIA | AuditScreen | Diagnostico clientes. |
| `lib/controllers/audit_coordinator.dart` | Abre edicion desde auditoria. | BAJA | AuditScreen | Navegacion a edit. |
| `lib/screens/history_screen.dart` | Lista sesiones, exporta, replay, backup/restore. | ALTA | Dashboard/MapAppBar | Historial y respaldo. |
| `lib/controllers/history_controller.dart` | Export CSV/KML/GPX/JSON, delete session, backup/restore. | ALTA | HistoryScreen | Historial, backups. |
| `lib/controllers/history_coordinator.dart` | Dialogos export/delete/restore. | MEDIA | HistoryController | UX historial. |
| `lib/screens/replay_screen.dart` | Reproduce/visualiza puntos de ruta. | MEDIA | HistoryScreen | Replay. |
| `lib/controllers/replay_controller.dart` | Carga puntos de una sesion. | MEDIA | ReplayScreen | Datos replay. |
| `lib/screens/bitacora_screen.dart` | UI bitacora diaria/semanal/stats/share. | MEDIA | Dashboard | Auditoria operativa. |
| `lib/controllers/bitacora_controller.dart` | Carga cambios, stats, texto compartir. | MEDIA | BitacoraScreen | Bitacora. |
| `lib/controllers/bitacora_coordinator.dart` | Comparte archivo por path. | BAJA | BitacoraScreen | Sharing. |
| `lib/export/export_helper.dart` | Genera XLSX/CSV/KML/GPX/backups y abre/compartir. | ALTA | History/Clients | Exportaciones y backups. |
| `lib/export/bitacora_exporter.dart` | Exporta bitacora a Excel/CSV/TXT. | MEDIA | Bitacora | Reportes bitacora. |
| `lib/utils/backup_helper.dart` | Copia `atlas.db` a carpeta externa. | ALTA | HistoryController | Respaldo. |
| `lib/utils/restore_helper.dart` | Lista/restaura backups y resetea DB singleton. | ALTA | HistoryController | Restauracion total. |
| `lib/import/import_helper.dart` | Importacion ERP automatica y Excel manual. | ALTA | Imports/ERP | Clientes desde Excel/ERP. |
| `lib/import/erp_scanner.dart` | Escanea `/storage/emulated/0/froid/backup/` para ZIP. | MEDIA | ErpSelectorScreen | Seleccion ERP. |
| `lib/import/erp_selector_screen.dart` | UI seleccion ZIP/DB y permisos Android. | ALTA | Dashboard | Importacion ERP. |
| `lib/import/erp_zip_importer.dart` | Extrae/lee DB ERP; mapea clientes y ventas diarias. | ALTA | ImportHelper/SalesImportService | Importaciones desde ERP. |
| `lib/import/datasources/erp_sqlite_client_data_source.dart` | Fuente alternativa para clientes ERP SQLite/ZIP. | MEDIA | No se ve uso directo en imports actuales | Riesgo bajo si no se usa, pero duplicado. |
| `lib/services/sales_import_service.dart` | Importa ventas historicas CSV, mensual, diaria ZIP/DB. | ALTA | DashboardController | Recomendaciones/ventas. |
| `lib/services/recommendation_service.dart` | Motor de pedido sugerido. | ALTA | RecommendationsPage | Predicciones, prioridad, cantidades. |
| `lib/screens/recommendations_page.dart` | UI pedido sugerido, crea `CommercialCart`. | ALTA | ClientInfoPanel | Flujo de pedido. |
| `lib/screens/order_summary_page.dart` | Resumen pedido y oportunidades de promociones. | ALTA | RecommendationsPage | Promociones en pedido. |
| `lib/services/commercial_cart.dart` | Mantiene pedido original/current PA. | MEDIA | Recommendations/OrderSummary | Cantidades del pedido. |
| `lib/services/commercial_rules_service.dart` | Reglas de unidades minimas/familias. | ALTA | Recomendaciones/insights | Cantidades y clasificacion. |
| `lib/services/product_name_service.dart` | Formatea marca/presentacion. | MEDIA | Recomendaciones/insights | Textos producto. |
| `lib/services/nearby_customer_service.dart` | Busca clientes cercanos por lat/lng. | ALTA | Recomendaciones/insights | Oportunidad territorial. |
| `lib/services/territory_intelligence_service.dart` | Genera insights por cliente y vecinos. | ALTA | InsightsPage | Inteligencia comercial. |
| `lib/screens/insights_page.dart` | UI de insights comerciales. | MEDIA | ClientInfoPanel | Consulta comercial. |
| `lib/services/commercial_insight_service.dart` | Construye insights desde modelos `CustomerInsight/Opportunity`. | BAJA/MEDIA | No se observa uso directo en UI actual | Puede ser legado. |
| `lib/formatters/customer_insight_formatter.dart` | Formatea mensajes de `CustomerInsight`. | BAJA | No se observa uso directo actual | Riesgo bajo. |
| `lib/services/analytics_service.dart` | Conteo/metricas desde DB. | BAJA/MEDIA | No se observa uso directo en pantallas revisadas | Analytics si se conecta. |
| `lib/services/product_catalog_service.dart` | Descarga/cache catalogo y promociones crudas; mapa por producto. | ALTA | CatalogScreen/OrderSummary | Catalogo/promos/cache. |
| `lib/services/product_catalog_repository.dart` | Lee cache `catalogo_cache.json` a mapa. | MEDIA | No se observa uso central salvo potencial legado | Cache catalogo. |
| `lib/services/product_resolver.dart` | Normaliza/resuelve producto en lista. | MEDIA | CatalogScreen | Busqueda/resolucion catalogo. |
| `lib/screens/catalog_screen.dart` | UI catalogo. | MEDIA | Dashboard | Consulta productos. |
| `lib/services/promotion_parser.dart` | Convierte JSON promociones a modelos. | ALTA | PromotionRepository | Todas las promociones. |
| `lib/services/promotion_scenario_evaluator.dart` | Evalua descuentos fijos/escalonados contra carrito. | MEDIA | No se ve usado por OrderSummary actual | Promos si se conecta. |
| `lib/services/promotions/promotion_repository.dart` | Descarga/cachea/promociones tipadas. | ALTA | OrderSummaryPage | Promociones. |
| `lib/services/promotions/promotion_opportunity_engine.dart` | Detecta oportunidades de combos. | ALTA | OrderSummaryPage | Oportunidades comerciales. |
| `lib/services/promotions/promotion_benefit_resolver.dart` | Resuelve beneficio de regalo. | MEDIA | No se ve uso directo actual | Beneficios tipo regalo. |
| `lib/models/*.dart` | Datos simples: insights, oportunidades, recomendacion, contexto visita. | MEDIA | Servicios/UI | Contratos de datos. |
| `lib/models/promotions/*.dart` | Contratos de promociones tipadas. | ALTA | Parser, engines | Promociones. |
| `lib/widgets/client_info_panel.dart` | Panel de cliente: editar, insights, recomendaciones. | ALTA | MapScreen | Acceso a funciones cliente. |
| `lib/widgets/client_marker_layer.dart` | Marcadores con estado visitado/seleccionado/recursos. | ALTA | MapScreen | Visualizacion mapa. |
| `lib/widgets/map_app_bar.dart` | AppBar mapa, accesos historial/auditoria/clientes. | MEDIA | MapScreen | Navegacion secundaria. |
| `lib/widgets/map_action_buttons.dart` | FABs de start/pause/stop/download/reset. | MEDIA | MapScreen | Acciones mapa. |
| `lib/widgets/map_route_selector.dart` | Dropdown/selector de rutas. | MEDIA | MapScreen | Filtro ruta. |
| `lib/widgets/map_move_mode_banner.dart` | Banner modo mover cliente. | BAJA | MapScreen | UX mover. |
| `lib/widgets/license_banner.dart` | Banner de licencia/trial/copia device id. | MEDIA | Dashboard | Estado licencia. |
| `lib/widgets/dashboard_button_grid.dart` | Widget grilla de botones. | BAJA | Dashboard | Layout. |
| `lib/widgets/commercial_insight_card.dart` | Card de insight. | BAJA | InsightsPage | UI insight. |
| `lib/license/license_service.dart` | Estado, activacion, trial, refresh licencia. | ALTA | Gate, banner, controllers | Acceso app. |
| `lib/license/license_repository.dart` | HTTP GET JSON licencia y fecha server via headers. | ALTA | LicenseService | Validacion remota. |
| `lib/license/license_cache.dart` | SharedPreferences token/device/expires/trial. | ALTA | LicenseService | Estado local licencia. |
| `lib/license/device_id_service.dart` | Genera hash SHA-256 con device info. | ALTA | LicenseService | Amarre dispositivo. |
| `lib/license/license_gate.dart` | Enrutador por estado licencia. | ALTA | App | Entrada app. |
| `lib/license/license_screen.dart` | UI activar token. | ALTA | LicenseGate | Activacion. |
| `lib/license/license_blocked_screen.dart` | UI licencia bloqueada/expirada. | ALTA | LicenseGate | Bloqueo. |
| `test/widget_test.dart` | Test basico de `LicenseScreen`. | BAJA | Flutter test | Cobertura minima. |
| `pubspec.yaml` | Dependencias/assets/config launcher icon. | ALTA | Build Flutter | Build/runtime. |
| `android/app/src/main/AndroidManifest.xml` | Permisos ubicacion, storage, foreground, app label. | ALTA Android | App Android | GPS/import/export/permisos. |
| `assets/app_icon.png` | Icono app. | BAJA | pubspec/launcher | Imagen marca. |
| `assets/video/splash.mp4` | Video splash. | BAJA/MEDIA | SplashScreen | Inicio visual. |
| `atlas-license-manager/*` | App Python CustomTkinter para administrar `licenses.json`. | MEDIA externa | Operador licencias | Gestion de licencias, no app Flutter. |
| `android/`, `ios/`, `web/`, `windows/`, `linux/`, `macos/` | Plantillas/plataformas Flutter. | MEDIA | Build multi-plataforma | Compilacion nativa. |
| `build/`, `.dart_tool/`, `.dart-tool/` | Generado/cache. | BAJA | Toolchain | No editar manualmente. |
| `README.md` | Generico Flutter, no documenta Territorio Atlas. | BAJA | Humanos | Documentacion insuficiente. |
| `lib/estructura.txt` | Inventario antiguo/desactualizado. | BAJA | Ningun import detectado | Confusion documental. |
| `tmp_debug.py`, `flutter_01..04.png`, `lib.zip` | Artefactos sueltos/debug/capturas/backup. | BAJA | No uso directo detectado | Limpieza/repositorio. |

---

## 5. Relaciones entre archivos

### Nodos mas acoplados

```text
DatabaseHelper
  <- ClientDao, SessionDao, PointDao, TrackingDao
  <- ChangeLogRepository, SalesHistoryRepository, DailySalesRepository
  <- ClientService, RecommendationService, TerritoryIntelligenceService
  <- RouteOptimizerService, NearbyCustomerService, AnalyticsService
  <- RecommendationsPage, SalesImportService
```

```text
ClientService
  <- AddClientController
  <- EditClientController
  <- ClientsOrderedController
  <- ImportHelper
  <- ErpSelectorScreen
  <- MapScreenInteractor
```

```text
MapScreen
  <- DashboardCoordinator.openMap/openFollow
  <- ClientsOrderedCoordinator.openMapEdit
  <- MapScreen pushReplacement edit/follow
  -> MapScreenController
  -> MapAppBar, MapActionButtons, MapRouteSelector, ClientMarkerLayer, ClientInfoPanel
```

```text
RecommendationService
  <- RecommendationsPage.loadSuggestions()
  -> DatabaseHelper
  -> NearbyCustomerService
  -> CommercialRulesService
  -> ProductNameService
```

```text
PromotionRepository
  <- OrderSummaryPage.loadPromotions()
  -> PromotionParser
  -> Promotion models
  -> HTTP/cache
```

### Acoplamientos peligrosos

- `ClientService.updateClient()` escribe en `clients` y tambien inserta bitacora en `ChangeLogRepository`. Si otra clase escribe `clients` directamente, puede saltarse auditoria.
- `MapScreenInteractor.moveClient()` llama `ClientService.updateClient()` y despues inserta otro `move_location` manualmente. Esto puede duplicar log de movimiento porque `ClientService.updateClient()` ya detecta `locationChanged`.
- `RecommendationsPage.loadSuggestions()` consulta `clients.external_id` directamente en UI antes de llamar `RecommendationService`.
- `ProductCatalogService` y `PromotionRepository` usan el mismo archivo de cache de promociones con nombres parecidos pero URLs/parseos distintos (`promotions_cache.json` vs `promociones_cache.json`).
- `MapAppBar` navega directamente a `HistoryScreen`, `AuditScreen`, `ClientsOrderedScreen`, saltando coordinadores globales.
- `DatabaseHelper._ensureCriticalSchema()` repara solo `sales_history` y `daily_sales_cache`, no todas las tablas.

---

## 6. SQLite

### Base principal

Archivo: `lib/db/database_helper.dart`

- DB: `atlas.db`
- Version: `13`
- Singleton: `DatabaseHelper.instance`
- Apertura: `_initDB('atlas.db')`
- Hooks: `onCreate: _createDB`, `onUpgrade: _onUpgrade`, `onOpen: _onOpen`

### Tablas

#### `clients`

Campos principales: `id`, `business_name`, `client_name`, `last_name_p`, `last_name_m`, `street`, `street1`, `street2`, `postal_code`, `number`, `colonia`, `route`, `frequency`, recursos (`has_fridge`, `has_display`, `has_cooler`, `has_tables`), `route_order`, `external_id`, `lat`, `lng`, `observations`.

Indice unico parcial:

```sql
CREATE UNIQUE INDEX idx_client_branch
ON clients(external_id, street, number, colonia)
WHERE external_id IS NOT NULL
```

Responsables:

- Crear/migrar: `DatabaseHelper`.
- Leer: `ClientDao`, `ClientRepository`, `MapControllerLogic`, `AuditController`, `RecommendationsPage`, `TerritoryIntelligenceService`, `NearbyCustomerService`, `RouteOptimizerService`.
- Escribir: `ClientService`, `ClientDao.deleteAllClients()`, importadores.

Riesgos:

- `ClientDao.deleteAllClients()` borra todos los clientes sin backup automatico.
- Integridad ruta/frecuencia/orden depende de codigo, no constraints.
- `external_id` no es unico por si solo; se combina con direccion.

#### `sessions`

Campos: `id`, `name`, `start_time`, `end_time`, `frequency`.

Responsables:

- `SessionDao.insertSession()`, `closeSession()`, `getActiveSession()`, `getSessions()`, `deleteSession()`.
- `SessionRepository` es wrapper.

Riesgos:

- `insertSession()` no guarda `frequency`, aunque existe columna.
- `getActiveSession()` toma el primer `end_time IS NULL`; si hay varias activas, no resuelve conflicto.

#### `points`

Campos: `id`, `session_id`, `lat`, `lng`, `timestamp`.

Responsables:

- `PointDao.insertPoint()`, `getRoutePointsRaw()`.
- `MapControllerLogic.onLocationUpdate()` inserta puntos en modo no-follow si tracking activo.
- `HistoryController` exporta desde `points`.

Riesgos:

- Sin foreign keys declaradas.
- Sesiones largas pueden crecer sin limite.

#### `session_visits`

Campos: `id`, `session_id`, `client_id`, `visit_time`.

Responsables:

- `SessionDao.registerVisit()`, `getVisitedClientIds()`, `getVisitedClientsOrdered()`.
- `FollowModeService` via `SessionRepository`.
- `MapScreenController.handleStop()` puede actualizar orden real desde visitas.

Riesgos:

- No tiene unique index, la duplicidad se previene por consulta previa en `SessionDao.registerVisit()`.

#### `daily_route_tracking`

Campos: `id`, `date`, `frequency`, `client_id`.

Indice unico:

```sql
CREATE UNIQUE INDEX idx_daily_tracking
ON daily_route_tracking(date, frequency, client_id)
```

Responsables:

- `TrackingDao`, `DailyTrackingService`, `FollowModeService`, `MapScreenInteractor.resetDailyVisits()`.

Riesgos:

- `clearDailyTracking()` borra todas las fechas, no solo hoy.

#### `change_log`

Campos: `id`, `client_id`, `route`, `frequency`, `change_type`, `old_value`, `new_value`, `created_at`.

Responsables:

- Insert: `ClientService`, `MapScreenInteractor.moveClient()`.
- Lectura/agrupacion: `ChangeLogRepository`.
- UI: `DashboardController`, `BitacoraController`.

Riesgos:

- `cleanOldLogs()` borra cambios anteriores al miercoles de la semana actual; es agresivo si se espera historial largo.
- Posible doble `move_location` al mover desde mapa.

#### `sales_history`

Campos: `sale_date`, `year_month`, `customer_id`, `business_name`, `product_id`, `brand`, `presentation`, `commercial_product_key`, `frequency`, `route`, `requested_boxes`, `sold_boxes`, `difference_boxes`, `import_batch_id`.

Indices: customer, route, product, date.

Responsables:

- `SalesHistoryRepository`.
- `SalesImportService.importSalesCsv()` y `importMonthlySalesCsv()`.
- `RecommendationService`, `TerritoryIntelligenceService`, `NearbyCustomerService`.

Riesgos:

- `customer_id` es INTEGER, pero se compara con `external_id` string en recomendaciones. SQLite lo tolera en muchos casos, pero puede causar inconsistencias si los IDs no son numericos.
- CSV se parsea con `split(';')`; no soporta campos con separador escapado.
- Fechas se parsean en varios sitios con logicas distintas.

#### `daily_sales_cache`

Campos: `sale_date`, `year_month`, `customer_id` TEXT, `business_name`, `route`, `product_code`, `brand`, `presentation`, `commercial_product_key`, `requested_units`, `requested_pieces`, `requested_boxes`, `import_batch_id`, `source_type`.

Responsables:

- `DailySalesRepository`.
- `SalesImportService.importDailySales()`.

Riesgos:

- No se observa uso posterior fuerte del cache para recomendaciones; parece preparado/diagnostico.
- `replaceDailySales()` probablemente reemplaza todo el cache, no incremental por fecha.

### Cuellos de botella SQLite

- `RecommendationService.getSuggestedOrder()` hace muchas consultas por producto dentro de un loop. Para clientes con muchos productos puede ser costoso.
- `TerritoryIntelligenceService.getInsights()` hace varias queries secuenciales, incluyendo `IN ($placeholders)` dinamico.
- `ClientService.updateClient()` hace muchas operaciones y logs fuera de una transaccion global.
- `ClientsOrderedController.deleteClient()` llama `ClientService.deleteClient()` y luego vuelve a reordenar con varias llamadas a `updateClientOrder()`, duplicando trabajo.

---

## 7. Mapa de funciones del sistema

### 7.1 Licenciamiento

Archivos:

- `lib/app/app.dart`
- `lib/license/license_gate.dart`
- `lib/license/license_service.dart`
- `lib/license/license_repository.dart`
- `lib/license/license_cache.dart`
- `lib/license/device_id_service.dart`
- `lib/license/license_screen.dart`
- `lib/license/license_blocked_screen.dart`
- `atlas-license-manager/*`

Flujo:

```text
App.licenseUrl
  -> LicenseService(LicenseRepository(url))
  -> LicenseGate._checkLicense()
      -> LicenseService.getStatusWithRefresh()
          -> cache token
          -> repository.fetchLicense(token)
          -> DeviceIdService.generate()
          -> cache.saveLicenseData()
      -> valid: SplashScreen
      -> notActivated: LicenseScreen
      -> expired: LicenseBlockedScreen
```

Funciones exactas:

- `LicenseService.activate(String token)`
- `LicenseService.getStatusWithRefresh({forceRefresh})`
- `LicenseService.registerSuccessfulSession()`
- `LicenseRepository.fetchLicense(String token)`
- `LicenseCache.saveActivation()`, `saveLicenseData()`, `incrementTrialSessions()`
- `DeviceIdService.generate()`

Entrada: token local, JSON remoto, device info, fecha actual/server.  
Salida: pantalla de entrada y estado `LicenseStatus`.  
Riesgo: alto. Cambios pueden bloquear toda la app.

### 7.2 Mapa, GPS y seguimiento

Archivos:

- `lib/screens/map_screen.dart`
- `lib/controllers/map_screen_controller.dart`
- `lib/controllers/map_controller.dart`
- `lib/controllers/map_screen_interactor.dart`
- `lib/controllers/map_screen_view_state.dart`
- `lib/services/follow_mode_service.dart`
- `lib/services/daily_tracking_service.dart`
- `lib/services/session_repository.dart`
- `lib/dao/session_dao.dart`, `point_dao.dart`, `tracking_dao.dart`

Flujo modo edicion:

```text
MapScreen.initState()
  -> MapScreenController.initialize(followMode: false)
      -> MapControllerLogic.initialize()
          -> loadClients()
          -> _checkActiveSession()
  -> initLocation()
      -> Geolocator stream
      -> MapControllerLogic.onLocationUpdate()
          -> insertPoint() si tracking activo y no pausado
```

Flujo modo seguimiento:

```text
DashboardCoordinator.openFollow()
  -> seleccion frecuencia
  -> MapScreen(followMode: true, frequency)
  -> MapControllerLogic.initialize(follow: true)
      -> loadClients() filtro frequency
      -> getActiveSession() o insertSession("Ruta automática")
  -> onLocationUpdate()
      -> FollowModeService.processLocation()
          -> distancia a clientes
          -> DailyTrackingService.markVisited()
          -> SessionRepository.registerVisit()
      -> UI marca visitado
```

Funciones exactas:

- `MapScreenController.initLocation()`
- `MapControllerLogic.initialize()`
- `MapControllerLogic.loadClients()`
- `MapControllerLogic.onLocationUpdate()`
- `FollowModeService.processLocation()`
- `DailyTrackingService.markVisited()`
- `SessionRepository.insertPoint()`, `registerVisit()`

Riesgos:

- Alto consumo si GPS stream no se cancela: `MapScreenController.dispose()` si cancela `_positionSubscription`.
- Velocidad GPS filtra solo >150 km/h.
- `isRouteCompleted()` compara `visitedToday.length` contra total de clientes por frecuencia, pero `visitedToday` puede acumular ids duplicados si se agregan manualmente sin set; DAO ignora duplicados, lista no necesariamente.

### 7.3 Alta, edicion, borrado y orden de clientes

Archivos:

- `lib/screens/add_client_screen.dart`
- `lib/controllers/add_client_controller.dart`
- `lib/screens/edit_client_screen.dart`
- `lib/controllers/edit_client_controller.dart`
- `lib/services/client_service.dart`
- `lib/db/change_log_repository.dart`
- `lib/dao/client_dao.dart`

Flujo alta:

```text
Map tap
  -> MapScreenController.handleMapTap()
  -> MapScreenCoordinator.navigateToAddClient()
  -> AddClientScreen
  -> AddClientController.saveClient()
      -> ClientService.insertClient()
          -> SELECT MAX(route_order)
          -> INSERT clients
          -> INSERT change_log create_client
```

Flujo edicion:

```text
EditClientScreen._loadClient()
  -> EditClientController.loadClient()
      -> ClientDao.getClientById()
EditClientScreen._save()
  -> EditClientController.saveClient()
      -> ClientService.updateClient()
          -> detecta cambios
          -> reordena si ruta/frecuencia/orden cambia
          -> UPDATE clients
          -> INSERT change_log por cada cambio
```

Riesgos:

- `ClientService.updateClient()` concentra muchas responsabilidades.
- Muchos updates fuera de una unica transaccion atomica.
- `deleteClient()` reordena despues de borrar, pero `ClientsOrderedController.deleteClient()` tambien reordena.

### 7.4 Importacion ERP/Excel/clientes

Archivos:

- `lib/import/erp_selector_screen.dart`
- `lib/import/erp_scanner.dart`
- `lib/import/erp_zip_importer.dart`
- `lib/import/import_helper.dart`
- `lib/services/client_service.dart`
- `lib/import/datasources/erp_sqlite_client_data_source.dart` (alternativo/no uso directo detectado)

Flujo ERP:

```text
Dashboard -> DashboardController.importERP()
  -> DashboardCoordinator.importERP()
  -> ErpSelectorScreen
      -> ErpScanner.scan()
      -> ErpZipImporter.importZip(path)
          -> _extractDbFromZip()
          -> _processDb()
              -> lee SYS_PARAMETROS, CTE_CLIENTE
              -> mapea rows a schema clients
      -> ClientService.importClients(rows)
          -> valida external_id/frequency/lat/lng
          -> update/insert por external_id+street+number+colonia
```

Riesgos:

- Rutas Android hardcodeadas: `/storage/emulated/0/froid/backup/`.
- Dependencia fuerte de nombres de tablas ERP: `SYS_PARAMETROS`, `CTE_CLIENTE`, columnas `MAP_X`, `MAP_Y`, etc.
- No hay adaptador formal para distintos ERP.

### 7.5 Importacion de ventas

Archivos:

- `lib/services/sales_import_service.dart`
- `lib/db/sales_history_repository.dart`
- `lib/db/daily_sales_repository.dart`
- `lib/import/erp_zip_importer.dart`
- `lib/controllers/dashboard_controller.dart`

Flujos:

```text
importSalesCsv()
  -> FilePicker CSV
  -> parse ';'
  -> SalesHistoryRepository.replaceSalesBatch()
      -> DELETE sales_history
      -> INSERT batch
```

```text
importMonthlySalesCsv()
  -> FilePicker CSV
  -> detect yearMonth
  -> SalesHistoryRepository.replaceMonthSales()
      -> DELETE sales_history WHERE year_month = ?
      -> INSERT batch
```

```text
importDailySales()
  -> FilePicker zip/db
  -> ErpZipImporter.importDailySales()
      -> _processDailyDb()
          -> PED_CLIENTEENC/PED_CLIENTEDET/CTE_CLIENTE
  -> DailySalesRepository.replaceDailySales()
  -> escribe CSV diagnostic en TerritorioAtlas/tablas
```

Riesgo: alto para recomendaciones. Si cambian headers CSV (`FECHA`, `CLIENTE`, `PRODUCTO`, etc.), falla silenciosamente o importa ceros.

### 7.6 Recomendaciones inteligentes

Archivos:

- `lib/screens/recommendations_page.dart`
- `lib/services/recommendation_service.dart`
- `lib/models/recommendation_item.dart`
- `lib/services/commercial_rules_service.dart`
- `lib/services/product_name_service.dart`
- `lib/services/nearby_customer_service.dart`
- `lib/services/commercial_cart.dart`
- `lib/screens/order_summary_page.dart`

Flujo:

```text
ClientInfoPanel
  -> RecommendationsPage(customerId local)
      -> SELECT external_id, business_name FROM clients WHERE id = ?
      -> RecommendationService.getSuggestedOrder(externalId)
          -> SELECT lat/lng cliente
          -> NearbyCustomerService.getNearbyCustomers()
          -> SELECT DISTINCT sale_date FROM sales_history
          -> calcula ventana reciente 24 visitas
          -> SELECT perfil de visitas
          -> SELECT productos con purchase_visits >= 3
          -> loop por producto:
              -> SELECT visitas del producto
              -> calcula frecuencia, promedio, consistencia, weekday, dueFactor
              -> consulta soporte territorial nearby
              -> CommercialRulesService.normalizeQuantity()
              -> RecommendationItem
          -> ordena faltante/habitual/oportunidad + prioridad
          -> limita por promedio historico de productos/cajas
      -> CommercialCart(originalPS)
      -> UI chips score
```

Funciones exactas:

- `RecommendationsPage.loadSuggestions()`
- `RecommendationService.getSuggestedOrder(String customerId)`
- `_parseSaleDate()`
- `_average()`
- `_calculateConsistency()`
- `_sameWeekdayRatio()`
- `CommercialRulesService.normalizeQuantity()`
- `ProductNameService.format()`

Entrada: `clients.external_id`, `sales_history`, vecinos por coordenada.  
Salida: lista `RecommendationItem`, carrito inicial.  
Riesgos:

- Cliente local `id` se traduce a `external_id`; si no existe, no hay recomendacion.
- Varias consultas por producto: posible cuello de botella.
- Fechas con formato inconsistente reducen precision.

### 7.7 Promociones y oportunidades de pedido

Archivos:

- `lib/screens/order_summary_page.dart`
- `lib/services/promotions/promotion_repository.dart`
- `lib/services/promotion_parser.dart`
- `lib/services/product_catalog_service.dart`
- `lib/services/promotions/promotion_opportunity_engine.dart`
- `lib/models/promotions/*.dart`

Flujo:

```text
OrderSummaryPage.loadPromotions()
  -> PromotionRepository.loadPromotions()
      -> HTTP GET promociones.json
      -> cache promociones_cache.json
      -> PromotionParser.parse()
          -> DESCUENTO_FIJO | DESCUENTO_ESCALONADO | COMBO | REGALO
  -> ProductCatalogService.loadCatalogMap()
      -> HTTP GET catalogo_nuevo.json
      -> cache catalogo_cache.json
      -> Map<int, dynamic>
  -> PromotionOpportunityEngine.evaluate(cart, promotions, catalog)
      -> filtra ComboPromotion activos
      -> _normalizeCart()
      -> _evaluateComboOpportunity()
      -> PromotionOpportunity
  -> UI oportunidades
```

Riesgos:

- Solo se generan oportunidades para `ComboPromotion`; descuentos fijos/escalonados/regalos son parseados pero no presentados por `OrderSummaryPage`.
- Normalizacion tiene reglas hardcodeadas para `SKARCH`.
- Catalogo debe contener IDs de productos de promociones.

### 7.8 Insights comerciales

Archivos:

- `lib/screens/insights_page.dart`
- `lib/services/territory_intelligence_service.dart`
- `lib/models/commercial_insight.dart`
- `lib/widgets/commercial_insight_card.dart`
- `lib/services/nearby_customer_service.dart`
- `lib/services/commercial_rules_service.dart`

Flujo:

```text
ClientInfoPanel -> InsightsPage(contextData)
  -> TerritoryIntelligenceService.getInsights(context)
      -> local client id
      -> SELECT external_id, lat, lng FROM clients
      -> SELECT sales_history por external_id
      -> genera reorder insights
      -> NearbyCustomerService.getNearbyCustomers()
      -> productos vecinos no comprados por cliente
      -> genera opportunity insights
  -> CommercialInsightCard
```

Riesgo: medio/alto por dependencia en `sales_history.customer_id` vs `clients.external_id`.

### 7.9 Bitacora y auditoria

Archivos:

- `lib/db/change_log_repository.dart`
- `lib/controllers/bitacora_controller.dart`
- `lib/screens/bitacora_screen.dart`
- `lib/controllers/audit_controller.dart`
- `lib/screens/audit_screen.dart`

Flujo bitacora:

```text
ClientService / MapScreenInteractor
  -> ChangeLogRepository.insertChangeLog()
BitacoraController.loadChanges()
  -> cleanOldLogs()
  -> getDailyLogs()/getWeeklyLogs()
  -> getTodayStats()/getWeekStats()
  -> BitacoraScreen
```

Flujo auditoria:

```text
AuditController.loadClients()
  -> ClientDao.getAuditClients()
      -> SELECT clients + CASE missing_*
  -> filtra missing_id/frequency/order
  -> AuditScreen
```

Riesgo: limpiar logs automaticamente puede borrar evidencia historica.

### 7.10 Historial, replay, exportaciones y backup

Archivos:

- `lib/screens/history_screen.dart`
- `lib/controllers/history_controller.dart`
- `lib/controllers/history_coordinator.dart`
- `lib/screens/replay_screen.dart`
- `lib/controllers/replay_controller.dart`
- `lib/export/export_helper.dart`
- `lib/utils/backup_helper.dart`
- `lib/utils/restore_helper.dart`

Flujo:

```text
HistoryScreen
  -> HistoryController.loadSessions()
      -> SessionDao.getSessions()
  -> export option
      -> PointDao.getRoutePointsRaw()
      -> ExportHelper.exportCSV/KML/GPX/JSON/routeClientsKML
      -> openOrShare()
  -> backup
      -> BackupHelper.backupDatabase()
  -> restore
      -> RestoreHelper.listBackups()
      -> RestoreHelper.restoreFromFile()
      -> DatabaseHelper.resetDatabase()
```

Riesgo: restauracion reemplaza DB completa. Debe usarse con confirmacion y backup previo.

---

## 8. Flujos de datos

### SQLite -> servicios -> UI

```text
clients
  -> ClientDao / ClientRepository / ClientService
  -> Controllers
  -> MapScreen, ClientsOrderedScreen, AuditScreen, Add/Edit screens
```

```text
sales_history
  -> RecommendationService / TerritoryIntelligenceService / NearbyCustomerService
  -> RecommendationsPage / InsightsPage / OrderSummaryPage
```

```text
sessions + points + session_visits
  -> SessionDao / PointDao / SessionRepository
  -> MapControllerLogic / HistoryController / ReplayController / GuideService
  -> MapScreen / HistoryScreen / ReplayScreen
```

```text
change_log
  -> ChangeLogRepository
  -> DashboardController / BitacoraController
  -> DashboardScreen / BitacoraScreen
```

### JSON remoto -> cache -> modelos -> UI

```text
licenses.json GitHub
  -> LicenseRepository
  -> LicenseService
  -> LicenseCache SharedPreferences
  -> LicenseGate / LicenseBanner
```

```text
catalogo_nuevo.json GitHub
  -> ProductCatalogService.loadCatalog()
  -> catalogo_cache.json
  -> CatalogScreen / OrderSummaryPage
```

```text
promociones.json GitHub
  -> PromotionRepository.loadPromotions()
  -> promociones_cache.json
  -> PromotionParser
  -> Promotion models
  -> PromotionOpportunityEngine
  -> OrderSummaryPage
```

### Offline maps

```text
MapScreen action download
  -> MapScreenController.handleDownloadMap()
  -> MapScreenInteractor.downloadRouteMap()
  -> OfflineMapService.downloadRouteMap(route)
      -> ClientDao.getClientsByRoute(route)
      -> TileMathService.tilesForBounds()
      -> TileDownloadService.downloadTile()
          -> HTTP OSM tile
          -> app documents/offline_tiles/z/x/y.png
Map render
  -> LocalTileProvider
      -> app documents/offline_tiles
      -> fallback network TileLayer URL
```

### Navegacion

No hay router central. Navegacion por `Navigator.push`, `pushReplacement`, `pushAndRemoveUntil`.

Puntos principales:

- `DashboardCoordinator`: rutas principales.
- `MapScreenCoordinator`: agregar/editar desde mapa.
- `ClientsOrderedCoordinator`: editar/ver en mapa/exportar.
- `ClientInfoPanel`: edicion, insights, recomendaciones.
- `MapAppBar`: historial, auditoria, clientes.
- `LicenseCoordinator`: desbloqueo a dashboard.

---

## 9. Funciones criticas y riesgo

### Alto riesgo

- `DatabaseHelper._createDB()`, `_onUpgrade()`, `_ensureCriticalSchema()`: estructura DB.
- `ClientService.updateClient()`: edicion, orden, bitacora.
- `ClientService.importClients()`: importacion masiva.
- `ClientService.updateClientOrder()`: orden operativo.
- `MapControllerLogic.onLocationUpdate()`: GPS, tracking, visitas.
- `MapScreenController.handleStop()`: cierre seguimiento, orden real, borrado sesion.
- `FollowModeService.processLocation()`: visita automatica.
- `RecommendationService.getSuggestedOrder()`: motor comercial.
- `SalesImportService.importSalesCsv()/importMonthlySalesCsv()/importDailySales()`: alimenta historico.
- `PromotionParser.parse()`: contrato JSON promociones.
- `PromotionOpportunityEngine.evaluate()`: oportunidades.
- `LicenseService.getStatusWithRefresh()`: acceso app.

### Medio riesgo

- `RouteOptimizerService.generateLogicalRoute()`
- `OfflineMapService.downloadRouteMap()`
- `TileDownloadService.downloadTile()`
- `TerritoryIntelligenceService.getInsights()`
- `ChangeLogRepository.cleanOldLogs()`, `getDailyLogs()`, `getWeeklyLogs()`
- `ExportHelper.export*()`
- `BackupHelper.backupDatabase()`, `RestoreHelper.restoreFromFile()`
- `DashboardCoordinator` y coordinadores de navegacion.

### Bajo riesgo

- Modelos simples en `lib/models/*`.
- Widgets puramente visuales como `CommercialInsightCard`, `MapMoveModeBanner`.
- Tema global, aunque afecta visualmente a toda app.
- `README.md`, `estructura.txt`, capturas.

---

## 10. Mapa de modificaciones: "Si quiero cambiar X..."

### Cambiar logica de recomendaciones

Archivo principal: `lib/services/recommendation_service.dart`  
Funciones: `getSuggestedOrder()`, `_calculateConsistency()`, `_sameWeekdayRatio()`, `_parseSaleDate()`.  
Secundarios: `lib/models/recommendation_item.dart`, `lib/services/commercial_rules_service.dart`, `lib/screens/recommendations_page.dart`.  
Riesgos: cambia cantidad sugerida, prioridad, clasificacion `faltante/habitual/oportunidad`, limite de productos/cajas.

### Cambiar calculo de prioridad

Principal: `RecommendationService.getSuggestedOrder()` donde calcula `purchaseProbability`, `risk`, `priority`, `typeWeight()`.  
Secundarios: `RecommendationItem`, UI chips en `RecommendationsPage`.  
Riesgo: orden de sugerencias y tipo comercial.

### Cambiar promociones

Principal segun cambio:

- Formato JSON: `lib/services/promotion_parser.dart`.
- Fuente remota/cache: `lib/services/promotions/promotion_repository.dart`.
- Oportunidades de combo: `lib/services/promotions/promotion_opportunity_engine.dart`.
- UI: `lib/screens/order_summary_page.dart`.
- Modelos: `lib/models/promotions/*.dart`.

Riesgo: si el JSON remoto cambia, parser puede saltar promociones o devolver lista vacia.

### Cambiar catalogo

Principal: `lib/services/product_catalog_service.dart`.  
Funciones: `loadCatalog()`, `_decodeCatalog()`, `loadCatalogMap()`.  
Secundarios: `lib/screens/catalog_screen.dart`, `lib/services/product_resolver.dart`, `OrderSummaryPage`.  
Riesgo: promociones dependen de IDs en catalogo.

### Cambiar cache

Licencia: `lib/license/license_cache.dart`.  
Catalogo: `lib/services/product_catalog_service.dart`, `product_catalog_repository.dart`.  
Promos: `lib/services/promotions/promotion_repository.dart`.  
Tiles: `lib/services/tile_download_service.dart`, `lib/map/local_tile_provider.dart`.  
DB backup: `lib/utils/backup_helper.dart`, `restore_helper.dart`.  
Riesgo: paths incompatibles con instalaciones existentes.

### Cambiar SQLite/schema

Principal: `lib/db/database_helper.dart`.  
Funciones: `_createDB()`, `_onUpgrade()`, `_ensureCriticalSchema()`.  
Secundarios obligatorios: DAOs, repositorios y servicios con SQL directo:

- `client_dao.dart`
- `session_dao.dart`
- `tracking_dao.dart`
- `point_dao.dart`
- `change_log_repository.dart`
- `client_service.dart`
- `recommendation_service.dart`
- `territory_intelligence_service.dart`
- `sales_import_service.dart`
- `route_optimizer_service.dart`
- `nearby_customer_service.dart`

Riesgo: altisimo. Hay muchas consultas raw por nombre de columna.

### Cambiar clientes

Principal: `lib/services/client_service.dart`, `lib/dao/client_dao.dart`.  
UI: `add_client_screen.dart`, `edit_client_screen.dart`, `clients_ordered_screen.dart`, `client_info_panel.dart`, `client_marker_layer.dart`.  
DB: `clients` en `DatabaseHelper`.  
Import: `ImportHelper`, `ErpZipImporter`.  
Riesgo: mapa, auditoria, recomendaciones, ruta, exports.

### Cambiar orden de ruta

Principal: `ClientService.updateClientOrder()`, `ClientService.updateRouteOrderFromVisit()`, `RouteOptimizerService.generateLogicalRoute()`.  
UI/control: `ClientsOrderedController.reorderClient()`, `MapScreenController.handleStop()`.  
DB: `clients.route_order`, `session_visits.visit_time`.  
Riesgo: seguimiento y orden operativo.

### Cambiar busqueda/filtros de clientes

Principal: `ClientsOrderedController.visibleClients`, `routes`, `setFrequencyFilter()`, `setRouteFilter()`.  
Secundarios: `ClientsOrderedScreen`, `ClientDao.getOrderedClients()`, `ClientDao.getClientsByRoute()`.  
Riesgo: reordenamiento depende de la lista visible y grupo ruta/frecuencia.

### Cambiar navegacion

Principales:

- `DashboardCoordinator`
- `MapScreenCoordinator`
- `ClientsOrderedCoordinator`
- `HistoryCoordinator`
- `LicenseCoordinator`
- `ClientInfoPanel`
- `MapAppBar`
- `SplashScreen`

Riesgo: no hay router central; hay navegacion distribuida.

### Cambiar diseno de tarjetas

Dashboard: `dashboard_screen.dart`, `dashboard_button_grid.dart`, `license_banner.dart`.  
Recomendaciones: `recommendations_page.dart`.  
Promos/resumen: `order_summary_page.dart`.  
Insights: `commercial_insight_card.dart`, `insights_page.dart`.  
Clientes mapa: `client_info_panel.dart`, `client_marker_layer.dart`.  
Riesgo: bajo/medio si solo UI.

### Cambiar mapa/tiles offline

Principales: `local_tile_provider.dart`, `offline_map_service.dart`, `tile_download_service.dart`, `tile_math_service.dart`, `map_screen.dart`.  
Riesgo: offline y fallback red.

### Cambiar seguimiento automatico

Principal: `follow_mode_service.dart`.  
Secundarios: `MapControllerLogic.onLocationUpdate()`, `DailyTrackingService`, `SessionRepository`, `TrackingDao`, `SessionDao`.  
Riesgo: visitas automaticas, ruta completada, bitacora indirecta.

### Cambiar importacion ERP

Principal: `erp_zip_importer.dart`.  
UI: `erp_selector_screen.dart`, `erp_scanner.dart`.  
Persistencia: `ClientService.importClients()`.  
Riesgo: si cambian tablas ERP, falla importacion.

### Cambiar importacion de ventas historicas

Principal: `SalesImportService.importSalesCsv()`, `importMonthlySalesCsv()`.  
Persistencia: `SalesHistoryRepository`.  
Consumidores: `RecommendationService`, `TerritoryIntelligenceService`.  
Riesgo: recomendaciones incorrectas.

### Cambiar predicciones/insights territoriales

Principal: `territory_intelligence_service.dart`, `nearby_customer_service.dart`.  
UI: `insights_page.dart`, `commercial_insight_card.dart`.  
DB: `sales_history`, `clients`.  
Riesgo: mensajes comerciales y oportunidades.

### Cambiar licencia/trial

Principal: `license_service.dart`.  
Cache: `license_cache.dart`.  
Remoto: `license_repository.dart`.  
UI: `license_gate.dart`, `license_screen.dart`, `license_blocked_screen.dart`, `license_banner.dart`.  
Herramienta externa: `atlas-license-manager`.  
Riesgo: bloqueo total app.

---

## 11. Matriz de impacto

| Quiero cambiar | Archivo principal | Archivos secundarios | Riesgo |
|---|---|---|---|
| Inicio app | `lib/main.dart`, `lib/app/app.dart` | `license_gate.dart`, `splash_screen.dart` | ALTO |
| Licencia | `license_service.dart` | `license_cache.dart`, `license_repository.dart`, `device_id_service.dart`, `license_gate.dart` | ALTO |
| Dashboard | `dashboard_screen.dart` | `dashboard_controller.dart`, `dashboard_coordinator.dart` | MEDIO |
| Mapa UI | `map_screen.dart` | `map_* widgets`, `map_screen_controller.dart` | ALTO |
| GPS/tracking | `map_controller.dart` | `follow_mode_service.dart`, `session_repository.dart`, `daily_tracking_service.dart` | ALTO |
| Clientes | `client_service.dart` | `client_dao.dart`, add/edit/list/map screens | ALTO |
| Orden ruta | `client_service.dart` | `clients_ordered_controller.dart`, `route_optimizer_service.dart` | ALTO |
| Importar ERP clientes | `erp_zip_importer.dart` | `erp_selector_screen.dart`, `import_helper.dart`, `client_service.dart` | ALTO |
| Importar ventas | `sales_import_service.dart` | `sales_history_repository.dart`, `daily_sales_repository.dart` | ALTO |
| Recomendaciones | `recommendation_service.dart` | `recommendations_page.dart`, `commercial_rules_service.dart`, `nearby_customer_service.dart` | ALTO |
| Promociones | `promotion_repository.dart`, `promotion_parser.dart` | `promotion_opportunity_engine.dart`, `order_summary_page.dart` | ALTO |
| Catalogo | `product_catalog_service.dart` | `catalog_screen.dart`, `product_resolver.dart`, `order_summary_page.dart` | MEDIO/ALTO |
| Insights | `territory_intelligence_service.dart` | `insights_page.dart`, `commercial_insight_card.dart` | MEDIO/ALTO |
| Bitacora | `change_log_repository.dart` | `bitacora_controller.dart`, `client_service.dart` | ALTO |
| Auditoria | `client_dao.dart` | `audit_controller.dart`, `audit_screen.dart` | MEDIO |
| Exportaciones | `export_helper.dart` | `history_controller.dart`, `clients_ordered_screen.dart` | MEDIO/ALTO |
| Backup/restore | `backup_helper.dart`, `restore_helper.dart` | `history_controller.dart`, `database_helper.dart` | ALTO |
| Offline maps | `offline_map_service.dart` | `tile_download_service.dart`, `local_tile_provider.dart`, `tile_math_service.dart` | MEDIO |
| SQLite schema | `database_helper.dart` | casi todos los servicios/DAO | ALTO |

---

## 12. Problemas detectados

1. `flutter analyze` / `dart analyze` no terminan en tiempos amplios. Puede indicar workspace pesado, cache/build grande o analyzer atorado. Conviene limpiar `build/` y revisar.

2. Doble bitacora posible al mover cliente desde mapa:
   - `MapScreenInteractor.moveClient()` llama `ClientService.updateClient()` con lat/lng.
   - `ClientService.updateClient()` ya detecta `locationChanged` e inserta `move_location`.
   - Luego `MapScreenInteractor.moveClient()` inserta otro `move_location`.

3. Logica de negocio concentrada:
   - `ClientService` tiene alta, baja, edicion, reordenamiento, importacion y bitacora.
   - `RecommendationService.getSuggestedOrder()` tiene calculo completo, queries y scoring en un solo metodo grande.
   - `DatabaseHelper` mezcla creacion, migraciones y reparacion.

4. Navegacion distribuida:
   - Coordinadores existen, pero `ClientInfoPanel`, `MapAppBar`, `SplashScreen`, pantallas y algunos controllers navegan directamente.

5. SQL directo fuera de repositorios:
   - `RecommendationsPage` consulta `clients`.
   - `RecommendationService`, `TerritoryIntelligenceService`, `RouteOptimizerService`, `NearbyCustomerService`, `SalesImportService` consultan SQLite directo.

6. Inconsistencia de cache promociones:
   - `ProductCatalogService` guarda `promotions_cache.json`.
   - `PromotionRepository` guarda `promociones_cache.json`.
   - Son flujos distintos para el mismo concepto.

7. Hardcoded paths Android:
   - `/storage/emulated/0/froid/backup/`
   - `/storage/emulated/0/TerritorioAtlas/backups`
   - `/storage/emulated/0/Documents/atlas`
   Esto puede fallar en Android moderno sin permisos especiales.

8. `MANAGE_EXTERNAL_STORAGE` en AndroidManifest es sensible para distribucion en Play Store.

9. `daily_route_tracking.clearDailyTracking()` borra todo el historial diario, no solo hoy.

10. `ChangeLogRepository.cleanOldLogs()` elimina logs anteriores al inicio de semana miercoles. Puede borrar historial esperado por usuario.

11. `sales_history.customer_id` es INTEGER, pero se consulta con `external_id` string desde clientes. Si algun `external_id` no es numerico, se rompe la relacion logica.

12. CSV parsing manual con `split(';')` y `split(',')` para export diario no maneja comillas, saltos, separadores dentro de campos.

13. `ProductCatalogRepository.loadCatalog()` asume JSON con `decoded['productos']`, mientras `ProductCatalogService._decodeCatalog()` soporta lista o mapa. Posible divergencia.

14. `PromotionScenarioEvaluator` y `PromotionBenefitResolver` parecen infra preparada pero no se observa uso en el flujo actual de `OrderSummaryPage`.

15. `CommercialInsightService`, `CustomerInsightFormatter`, `AnalyticsService`, `ErpSqliteClientDataSource` parecen parcialmente desacoplados/no usados por los flujos principales revisados. No se puede afirmar que sean muertos sin analisis dinamico, pero no tienen importadores evidentes en `lib`.

16. Encoding: varios textos aparecen con mojibake (`Ã³`, `Â¿`, `â€¢`). Esto indica archivos guardados o leidos con codificacion incorrecta. Puede afectar UI.

17. `SessionDao.insertSession()` no escribe `frequency` aunque la tabla la tiene.

18. No hay foreign keys declaradas entre `sessions`, `points`, `session_visits`, `clients`.

19. No hay tests para servicios criticos: recomendaciones, promociones, importadores, migraciones DB, seguimiento.

20. `build/` y artefactos grandes estan presentes en repo; dificultan analisis, versionado y tooling.

---

## 13. Recomendaciones de mejora

Prioridad estabilidad, sin reescritura grande:

1. Crear tests unitarios primero para:
   - `RecommendationService.getSuggestedOrder()`
   - `CommercialRulesService.normalizeQuantity()`
   - `PromotionParser.parse()`
   - `PromotionOpportunityEngine.evaluate()`
   - `ClientService.updateClientOrder()` y `updateClient()`

2. Corregir doble log de movimiento:
   - Elegir si el log vive solo en `ClientService.updateClient()` o solo en `MapScreenInteractor.moveClient()`.
   - Preferencia estable: dejarlo en `ClientService`, porque centraliza cambios de cliente.

3. Unificar acceso a datos:
   - Mover queries directas de `RecommendationService` y `TerritoryIntelligenceService` a repositorios dedicados gradualmente.
   - No hacerlo como gran reescritura; empezar por `SalesHistoryRepository`.

4. Dividir `ClientService`:
   - `ClientMutationService`: alta/edicion/baja.
   - `ClientOrderingService`: route_order.
   - `ClientImportService`: importacion.
   Mantener fachada `ClientService` temporal para no romper UI.

5. Dividir `RecommendationService`:
   - `RecommendationRepository`: queries.
   - `RecommendationScorer`: calculo score.
   - `RecommendationLimiter`: limite por visita/cajas.
   Primero con tests.

6. Centralizar navegacion:
   - Mantener coordinadores existentes.
   - Sacar navegacion directa de `ClientInfoPanel` y `MapAppBar` hacia coordinadores.

7. Normalizar fechas:
   - Crear `DateParsingService` usado por `SalesImportService`, `RecommendationService`, `ErpZipImporter`.

8. Revisar estrategia de bitacora:
   - Cambiar `cleanOldLogs()` para no borrar automaticamente, o hacerlo configurable.

9. Unificar caches de promociones:
   - Decidir entre `promotions_cache.json` y `promociones_cache.json`.
   - Usar un unico servicio tipado para promociones.

10. Controlar paths Android:
   - Encapsular rutas externas en un `StoragePathsService`.
   - Evitar strings hardcodeados repartidos.

11. Limpiar repo:
   - Excluir `build/`, `.dart_tool/`, `.dart-tool/`.
   - Revisar si `lib.zip`, capturas y `tmp_debug.py` deben vivir fuera del repo.

12. Corregir encoding a UTF-8:
   - Los textos UI con mojibake deben corregirse. Esto mejora profesionalismo sin tocar logica.

13. Indices adicionales potenciales:
   - `clients(route, frequency, route_order)`
   - `session_visits(session_id, client_id)` unique
   - `points(session_id, timestamp)`
   - evaluar `sales_history(customer_id, product_id, sale_date)`

14. Agregar validaciones de integridad:
   - Transacciones alrededor de reordenamientos complejos.
   - Constraints o indices para evitar sesiones/visitas duplicadas.

---

## 14. Dependencias externas y sincronizacion

Red:

- Licencias: `https://raw.githubusercontent.com/charly-40/atlas-license/main/licenses.json` en `App.licenseUrl`.
- Catalogo: `https://raw.githubusercontent.com/charly-40/elrefri-catalogo/main/catalogo_nuevo.json` en `ProductCatalogService`.
- Promociones: `https://raw.githubusercontent.com/charly-40/elrefri-catalogo/main/promociones.json` y variante `refs/heads/main` en `PromotionRepository`.
- Tiles: `https://tile.openstreetmap.org/{z}/{x}/{y}.png`.
- `atlas-license-manager/core/github_sync.py`: usa API GitHub con `config.json`, pero `github_repo` y `github_token` estan vacios en repo.

Cache:

- Licencia: `SharedPreferences`.
- Catalogo: app documents `catalogo_cache.json`.
- Promos: app documents `promotions_cache.json` y `promociones_cache.json`.
- Tiles: app documents `offline_tiles/z/x/y.png`.
- DB: `atlas.db` via sqflite.
- Backups: `/storage/emulated/0/TerritorioAtlas/backups`.

---

## 15. Conclusiones

Territorio Atlas ya es una app operacional compleja. Su valor esta en la union de mapa, clientes, historial comercial, recomendaciones y promociones. El mayor riesgo tecnico no es una pieza aislada sino la cantidad de logica critica repartida entre UI, controllers, services y SQL directo.

Los cambios mas delicados son SQLite, clientes, recomendaciones, promociones, seguimiento GPS y licencia. Los cambios de UI son mas seguros siempre que no toquen `ClientInfoPanel`, `MapScreen` o `RecommendationsPage` sin entender sus flujos.

La mejora mas rentable no es reescribir: es agregar tests a los motores comerciales, separar poco a poco queries de calculos, corregir duplicidades de bitacora/cache y limpiar rutas/encoding. Con eso el sistema queda mucho mas mantenible sin romper su operacion actual.
