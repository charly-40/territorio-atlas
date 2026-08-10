# Auditoria operativa total - Territorio Atlas

Fecha de auditoria local: 2026-05-28  
Base analizada: `C:\mis programas\tracker_osm`  
Alcance real: `lib`, `test`, `assets`, `atlas-license-manager`, `pubspec.yaml`. Las carpetas `android`, `ios`, `linux`, `macos`, `web`, `windows`, `.dart_tool` y `build` son mayormente scaffolding/build de Flutter; se consideran relevantes solo por integracion, no por logica de negocio.

Validacion:
- `flutter analyze`: OK, sin issues.
- `flutter test`: no concluyo. Primer intento expiro a 120s; segundo intento crasheo por `PathExistsException` copiando `build/native_assets/windows/sqlite3.dll`. Esto parece un problema de artefactos nativos de SQLite en Windows/build, no un fallo de test funcional deducible.

## 1. Resumen ejecutivo

Territorio Atlas es una app Flutter local-first con SQLite (`atlas.db`) como fuente principal para territorio, clientes, recorridos, visitas, bitacora y ventas. La arquitectura real es una mezcla de capas:

`main.dart` -> `App` -> `LicenseGate` -> `SplashScreen` -> `SelectOperationScreen` -> `DashboardScreen` -> pantallas funcionales -> controladores -> servicios/DAO -> `DatabaseHelper` -> SQLite.

El estado se maneja principalmente con `ChangeNotifier` manual en controladores (`MapScreenController`, `MapControllerLogic`, `DashboardController`, `ClientsOrderedController`, etc.). No hay Provider/Riverpod/BLoC global. El contexto activo de operacion se guarda globalmente en `OperationContextService.activeRoute` y `OperationContextService.activeFrequency`.

Los archivos mas criticos son:
- `lib/db/database_helper.dart`: schema SQLite, migraciones, reparacion de schema.
- `lib/services/client_service.dart`: insercion/edicion/borrado/importacion de clientes, reordenamiento, bitacora.
- `lib/controllers/map_controller.dart` y `lib/controllers/map_screen_controller.dart`: GPS, sesiones, seguimiento, visitas, mapa.
- `lib/db/change_log_repository.dart`: bitacora operativa, reportes CRS, sincronizacion ERP.
- `lib/services/recommendation_service.dart`: pedido sugerido desde `sales_history`.
- `lib/services/territory_intelligence_service.dart`: insights comerciales desde historial y vecinos.
- `lib/services/promotions/promotion_repository.dart`, `lib/services/promotion_parser.dart`, `lib/services/promotions/promotion_opportunity_engine.dart`, `lib/screens/promotions_screen.dart`, `lib/screens/order_summary_page.dart`: promociones y oportunidades.
- `lib/import/erp_zip_importer.dart`, `lib/services/sales_import_service.dart`, `lib/import/import_helper.dart`: entradas de datos ERP/CSV/Excel.

## 2. Arquitectura general

### Flujo principal

```text
lib/main.dart
  -> initializeDateFormatting('es')
  -> RestartWidget
  -> lib/app/app.dart App
  -> MaterialApp(theme: AppTheme.lightTheme)
  -> LicenseGate(service: LicenseService)
  -> LicenseService + LicenseRepository + LicenseCache + DeviceIdService
  -> SplashScreen(video assets/video/splash.mp4)
  -> SelectOperationScreen
  -> OperationContextService.setContext(route, frequency)
  -> DashboardScreen
  -> DashboardController / DashboardCoordinator
  -> pantallas operativas
```

### Capas reales

```text
UI
  screens/*.dart
  widgets/*.dart

Coordinacion UI/navegacion
  controllers/*_coordinator.dart

Estado y casos de uso de pantalla
  controllers/*_controller.dart

Servicios de dominio
  services/*.dart
  services/promotions/*.dart

Acceso a datos
  dao/*.dart
  db/*.dart

Modelos/DTO
  models/*.dart
  models/promotions/*.dart

Integraciones externas
  import/*.dart
  export/*.dart
  license/*.dart
  map/local_tile_provider.dart
```

Patron arquitectonico: MVC/MVVM manual parcial. Las pantallas crean controladores, los controladores delegan a coordinadores/servicios, y los servicios/DAO hablan con SQLite. Hay excepciones importantes: algunas pantallas consultan SQLite directamente (`SelectOperationScreen`, `RecommendationsPage`) y varias pantallas contienen bastante logica de presentacion y negocio (`promotions_screen.dart`, `catalog_screen.dart`, `dashboard_screen.dart`).

### Manejo de estado

- `ChangeNotifier`: `DashboardController`, `MapScreenController`, `MapControllerLogic`, `MapScreenViewState`, `ClientsOrderedController`, `AddClientController`, `EditClientController`, `AuditController`, `HistoryController`, `BitacoraController`, `OfflineMapsController`, `ReplayController`, `LicenseController`.
- `setState`: pantallas comerciales/catalogo/promociones/splash/importador y varias pantallas UI.
- Estado global estatico: `OperationContextService.activeRoute`, `OperationContextService.activeFrequency`.
- Persistencia simple: `LicenseCache` usa `SharedPreferences`.
- Cache de red/JSON: `ProductCatalogService` (`catalogo_cache.json`, `promotions_cache.json`) y `PromotionRepository` (`promociones_cache.json`) en documents directory.

## 3. SQLite profundo

Archivo rector: `lib/db/database_helper.dart`, version DB `16`, archivo `atlas.db`.

### Tablas reales

| Tabla | Responsable schema | Uso principal | Archivos consumidores |
|---|---|---|---|
| `clients` | `DatabaseHelper._createDB`, `_onUpgrade`, `_ensureClientErpIdentitySchema` | Clientes, ruta, frecuencia, orden, ERP id, recursos, ubicacion | `ClientDao`, `ClientService`, `MapControllerLogic`, `NearbyCustomerService`, `SelectOperationScreen`, `OfflineMapService`, `RecommendationService`, `TerritoryIntelligenceService` |
| `sessions` | `DatabaseHelper._createDB`, `_ensureSessionsContextSchema` | Recorridos grabados/importados, contexto ruta/frecuencia | `SessionDao`, `SessionRepository`, `HistoryController`, `RouteImportService`, `GuideService` |
| `points` | `DatabaseHelper._createDB` | Puntos GPS por sesion | `PointDao`, `SessionDao.exportSession`, `GuideService`, `ReplayController`, exportadores |
| `session_visits` | `DatabaseHelper._createDB` | Clientes visitados por sesion | `SessionDao`, `VisitRegistrationService`, aprendizaje de orden |
| `daily_route_tracking` | `DatabaseHelper._createDB`, indice unico `idx_daily_tracking` | Visitados del dia por frecuencia | `TrackingDao`, `DailyTrackingService`, `MapControllerLogic` |
| `change_log` | `DatabaseHelper._createDB`, `ChangeLogRepository` | Bitacora CRS/ERP de altas, bajas, ediciones, movimientos | `ClientService`, `BitacoraController`, `DashboardController`, `OperationalMovementService`, `ErpSyncScreen` |
| `sales_history` | `DatabaseHelper._createSalesHistoryTable` | Historial comercial mensual/general | `SalesHistoryRepository`, `RecommendationService`, `TerritoryIntelligenceService`, `AnalyticsService` |
| `daily_sales_cache` | `DatabaseHelper._createDailySalesCacheTable` | Ventas/pedidos diarios importados desde FROG | `DailySalesRepository`, `SalesImportService` |

### Indices

- `idx_client_erp_identity` en `clients(external_id, external_branch_id)`.
- `idx_daily_tracking` unico en `daily_route_tracking(date, frequency, client_id)`.
- `idx_change_log_date` en `change_log(created_at)`.
- `idx_sales_customer`, `idx_sales_route`, `idx_sales_product`, `idx_sales_date`.
- `idx_daily_sales_customer`, `idx_daily_sales_date`, `idx_daily_sales_product`.

### Riesgos SQLite

- `clients.external_id` se usa como texto ERP, mientras `sales_history.customer_id` se crea como `INTEGER NOT NULL`; las consultas comparan `customer_id = externalId/customerId`. SQLite tolera tipos dinamicos, pero hay riesgo de inconsistencias cuando IDs tienen ceros a la izquierda o formatos no numericos.
- `daily_sales_cache.customer_id` es `TEXT`, distinto de `sales_history.customer_id INTEGER`.
- No hay claves foraneas declaradas entre `sessions`/`points`/`session_visits` ni `clients`/`change_log`; la integridad depende del codigo.
- `DatabaseHelper._columnExists` arma `PRAGMA table_info($tableName)` con interpolacion. Es interno, pero no parametrizado.
- `RecommendationService.getSuggestedOrder` ejecuta queries por producto dentro de un loop; puede crecer a cuello de botella con muchos productos.
- `TerritoryIntelligenceService.getInsights` tambien hace varias consultas por cliente y vecinos.
- `ChangeLogRepository.cleanOldLogs` borra bitacora anterior al miercoles de la semana actual; esto puede eliminar evidencia historica si alguien esperaba trazabilidad larga.

## 4. Mapa maestro del sistema

```text
App/Bootstrap
  lib/main.dart
  lib/app/app.dart
  lib/theme/app_theme.dart
  lib/utils/restart_widget.dart

Licencia
  lib/license/license_gate.dart
  lib/license/license_service.dart
  lib/license/license_repository.dart
  lib/license/license_cache.dart
  lib/license/device_id_service.dart
  lib/license/license_screen.dart
  lib/license/license_blocked_screen.dart
  lib/widgets/license_banner.dart
  atlas-license-manager/*

Operacion y navegacion
  lib/screens/splash_screen.dart
  lib/screens/select_operation_screen.dart
  lib/screens/dashboard_screen.dart
  lib/controllers/dashboard_controller.dart
  lib/controllers/dashboard_coordinator.dart
  lib/services/operation_context_service.dart

Mapa / seguimiento / recorrido
  lib/screens/map_screen.dart
  lib/screens/follow_operation_screen.dart
  lib/screens/territorial_edit_screen.dart
  lib/controllers/map_screen_controller.dart
  lib/controllers/map_controller.dart
  lib/controllers/map_screen_interactor.dart
  lib/controllers/map_screen_coordinator.dart
  lib/controllers/map_screen_view_state.dart
  lib/services/follow_mode_service.dart
  lib/services/proximity_detection_service.dart
  lib/services/location_tracking_service.dart
  lib/services/visit_registration_service.dart
  lib/services/daily_tracking_service.dart
  lib/services/session_repository.dart
  lib/services/guide_service.dart
  lib/services/operational_learning_service.dart
  lib/widgets/client_marker_layer.dart
  lib/widgets/client_info_panel.dart
  lib/widgets/map_app_bar.dart
  lib/widgets/map_route_selector.dart
  lib/widgets/map_action_buttons.dart
  lib/widgets/map_move_mode_banner.dart

Clientes / territorio
  lib/screens/add_client_screen.dart
  lib/screens/edit_client_screen.dart
  lib/screens/clients_ordered_screen.dart
  lib/screens/audit_screen.dart
  lib/screens/territorial_organization_screen.dart
  lib/controllers/add_client_controller.dart
  lib/controllers/edit_client_controller.dart
  lib/controllers/clients_ordered_controller.dart
  lib/controllers/audit_controller.dart
  lib/services/client_service.dart
  lib/services/client_repository.dart
  lib/services/route_order_service.dart
  lib/dao/client_dao.dart

SQLite
  lib/db/database_helper.dart
  lib/db/change_log_repository.dart
  lib/db/sales_history_repository.dart
  lib/db/daily_sales_repository.dart
  lib/dao/session_dao.dart
  lib/dao/point_dao.dart
  lib/dao/tracking_dao.dart

Inteligencia comercial
  lib/screens/insights_page.dart
  lib/screens/recommendations_page.dart
  lib/screens/order_summary_page.dart
  lib/services/territory_intelligence_service.dart
  lib/services/recommendation_service.dart
  lib/services/nearby_customer_service.dart
  lib/services/commercial_rules_service.dart
  lib/services/product_name_service.dart
  lib/services/commercial_cart.dart
  lib/widgets/commercial_insight_card.dart
  lib/models/recommendation_item.dart
  lib/models/commercial_insight.dart
  lib/models/visit_context.dart

Catalogo y promociones
  lib/screens/commercial_access_screen.dart
  lib/screens/catalog_screen.dart
  lib/screens/promotions_screen.dart
  lib/services/product_catalog_service.dart
  lib/services/product_catalog_repository.dart
  lib/services/product_resolver.dart
  lib/services/promotion_parser.dart
  lib/services/promotion_scenario_evaluator.dart
  lib/services/promotions/promotion_repository.dart
  lib/services/promotions/promotion_opportunity_engine.dart
  lib/services/promotions/promotion_benefit_resolver.dart
  lib/models/promotions/*.dart

Import/export
  lib/screens/imports_screen.dart
  lib/screens/erp_sync_screen.dart
  lib/import/import_helper.dart
  lib/import/erp_zip_importer.dart
  lib/import/erp_scanner.dart
  lib/import/erp_selector_screen.dart
  lib/import/datasources/erp_sqlite_client_data_source.dart
  lib/services/sales_import_service.dart
  lib/services/route_import_service.dart
  lib/export/export_helper.dart
  lib/export/bitacora_exporter.dart
  lib/utils/backup_helper.dart
  lib/utils/restore_helper.dart
```

## 5. Mapa completo de archivos relevantes

| Archivo | Funcion real | Importancia | Quien lo usa | Que rompe si se modifica |
|---|---|---:|---|---|
| `lib/main.dart` | Inicializa Flutter/date formatting y monta `RestartWidget(App)` | Alta | runtime app | Arranque completo |
| `lib/app/app.dart` | Crea `MaterialApp`, tema y `LicenseGate`; contiene URL de licencias | Alta | `main.dart` | Licenciamiento/entrada app |
| `lib/theme/app_theme.dart` | Tema visual global | Media | `App` | Estilo global |
| `lib/utils/restart_widget.dart` | Reinicio manual de arbol Flutter | Media | `main.dart`, `HistoryScreen` | Restauracion/reinicio UI |
| `lib/license/license_service.dart` | Estado licencia, activacion, trial, revalidacion | Alta | `LicenseGate`, banners, dashboard | Acceso a la app |
| `lib/license/license_repository.dart` | HTTP a JSON remoto de licencias y fecha servidor | Alta | `LicenseService` | Activacion/revalidacion |
| `lib/license/license_cache.dart` | SharedPreferences de token/device/expires/trial | Alta | `LicenseService` | Persistencia de licencia |
| `lib/license/device_id_service.dart` | Hash de identificador de dispositivo | Alta | `LicenseService` | Vinculacion licencia-dispositivo |
| `lib/license/license_gate.dart` | Decide pantalla: splash, activacion o bloqueo | Alta | `App` | Flujo inicial |
| `lib/license/license_screen.dart` | UI activacion licencia | Media | `LicenseGate` | Activacion manual |
| `lib/license/license_blocked_screen.dart` | UI licencia expirada/bloqueada | Media | `LicenseGate` | Bloqueo/reintento |
| `lib/widgets/license_banner.dart` | Banner con estado/trial/device copy | Media | `DashboardScreen` | Indicadores licencia |
| `lib/screens/splash_screen.dart` | Reproduce `assets/video/splash.mp4` y navega a seleccion | Alta | `LicenseGate` | Entrada post-licencia |
| `lib/screens/select_operation_screen.dart` | Lee rutas/frecuencias de `clients`, setea `OperationContextService` | Alta | `SplashScreen` | Contexto operativo global |
| `lib/services/operation_context_service.dart` | Estado global ruta/frecuencia activa | Alta | muchos controladores/repositorios | Filtros por operacion |
| `lib/screens/dashboard_screen.dart` | Home funcional; tarjetas y accesos | Alta | `SelectOperationScreen` | Navegacion principal |
| `lib/controllers/dashboard_controller.dart` | Acciones dashboard, stats, importaciones | Alta | `DashboardScreen`, `ImportsScreen` | Accesos/importacion |
| `lib/controllers/dashboard_coordinator.dart` | Navegacion dashboard a mapa/clientes/imports/etc | Alta | `DashboardController` | Rutas de pantalla |
| `lib/db/database_helper.dart` | SQLite singleton, schema, migraciones, reparacion | Critica | todos los DAO/repositorios | Toda persistencia |
| `lib/dao/client_dao.dart` | Queries de clientes, auditoria/exportacion | Alta | controllers/services | Listados, mapa, auditoria |
| `lib/services/client_service.dart` | Mutaciones de clientes, import, orden, change_log | Critica | add/edit/list/map/import | Integridad territorial |
| `lib/services/client_repository.dart` | Fachada fina sobre `ClientDao` | Media | `MapControllerLogic` | Carga de clientes en mapa |
| `lib/controllers/add_client_controller.dart` | Estado y guardado alta cliente | Alta | `AddClientScreen` | Alta manual |
| `lib/screens/add_client_screen.dart` | Formulario alta cliente desde mapa | Media | `MapScreenCoordinator` | Alta UI |
| `lib/controllers/edit_client_controller.dart` | Carga/edita/borra cliente | Alta | `EditClientScreen` | Edicion/borrado |
| `lib/screens/edit_client_screen.dart` | Formulario edicion cliente | Media | clientes/mapa/auditoria | Edicion UI |
| `lib/controllers/clients_ordered_controller.dart` | Listado filtrado, borrar, reordenar | Alta | `ClientsOrderedScreen` | Orden de ruta |
| `lib/screens/clients_ordered_screen.dart` | UI listado ordenado/export/borrar | Media | dashboard/appbar | Clientes por operacion |
| `lib/screens/territorial_organization_screen.dart` | Reordenamiento manual por drag/save | Alta | dashboard | Orden territorial |
| `lib/controllers/audit_controller.dart` | Detecta clientes con faltantes | Media | `AuditScreen` | Auditoria datos cliente |
| `lib/screens/audit_screen.dart` | UI auditoria y salto a edicion | Media | dashboard/appbar | Limpieza de datos |
| `lib/controllers/map_controller.dart` | Logica de mapa, GPS, sesiones, visitas, follow mode | Critica | `MapScreenController` | Seguimiento completo |
| `lib/controllers/map_screen_controller.dart` | Orquesta mapa UI, Geolocator, mover cliente, rutas | Critica | `MapScreen`, `FollowOperationScreen`, `TerritorialEditScreen` | Mapa/seguimiento |
| `lib/controllers/map_screen_interactor.dart` | Puente controller-servicios para mapa | Alta | `MapScreenController` | Acciones mapa |
| `lib/controllers/map_screen_coordinator.dart` | Dialogos/navegacion mapa | Media | `MapScreenController` | Dialogos mapa |
| `lib/controllers/map_screen_view_state.dart` | Estado UI de rutas/mapa/descargas/mover | Alta | `MapScreenController` | Indicadores mapa |
| `lib/screens/map_screen.dart` | Mapa operativo principal | Alta | dashboard | Edicion/seguimiento visual |
| `lib/screens/follow_operation_screen.dart` | Pantalla especializada de seguimiento | Alta | dashboard | Seguimiento operativo |
| `lib/screens/territorial_edit_screen.dart` | Pantalla mapa para edicion territorial | Alta | dashboard | Mover clientes |
| `lib/widgets/client_marker_layer.dart` | Marcadores de clientes; tap/doble tap | Alta | mapa/follow/territorial | Interaccion clientes mapa |
| `lib/widgets/client_info_panel.dart` | Panel cliente: editar, insights, recomendaciones | Alta | mapa/follow | Entrada a IA comercial |
| `lib/widgets/map_app_bar.dart` | AppBar mapa con historia/auditoria/clientes/ruta | Media | `MapScreen` | Navegacion rapida |
| `lib/widgets/map_route_selector.dart` | Dropdown rutas | Baja | `MapScreen` | Seleccion ruta UI |
| `lib/widgets/map_action_buttons.dart` | FABs start/stop/pause/ruta | Media | `MapScreen` | Controles mapa |
| `lib/widgets/map_move_mode_banner.dart` | Banner modo mover cliente | Baja | mapa/follow/territorial | Feedback de mover |
| `lib/services/follow_mode_service.dart` | Deteccion por permanencia/proximidad | Alta | `MapControllerLogic` | Registro automatico |
| `lib/services/proximity_detection_service.dart` | Calculo clientes cercanos por distancia | Alta | follow/inteligencia | Deteccion cercana |
| `lib/services/visit_registration_service.dart` | Registra visita en sesion y dia | Alta | `MapControllerLogic` | Visitados |
| `lib/services/daily_tracking_service.dart` | Marca/lee visitados del dia | Alta | mapa | Progreso diario |
| `lib/dao/tracking_dao.dart` | DAO `daily_route_tracking` | Alta | `DailyTrackingService` | Visitados dia |
| `lib/services/session_repository.dart` | Fachada sesiones/puntos/visitas | Alta | mapa/import/history | Recorridos |
| `lib/dao/session_dao.dart` | CRUD sesiones/visitas/export session | Alta | `SessionRepository`, dashboard | Sesiones |
| `lib/dao/point_dao.dart` | Inserta/lista puntos GPS | Alta | sessions/replay/guide | Track GPS |
| `lib/services/guide_service.dart` | Construye polylines guia desde puntos | Media | mapa follow | Guias |
| `lib/services/operational_learning_service.dart` | Detecta ruptura de orden y propuesta de orden | Alta | `MapControllerLogic`, `MapScreenController` | Aprendizaje de ruta |
| `lib/screens/history_screen.dart` | UI historial de sesiones/export/restore | Media | dashboard/select | Historial |
| `lib/controllers/history_controller.dart` | Exporta sesiones, backup, restore | Alta | `HistoryScreen` | Export/restore |
| `lib/controllers/history_coordinator.dart` | Dialogos de export/restore/delete | Media | `HistoryController` | UX historial |
| `lib/screens/replay_screen.dart` | Reproduce ruta en mapa | Media | `HistoryScreen` | Replay |
| `lib/controllers/replay_controller.dart` | Carga puntos de sesion | Media | `ReplayScreen` | Replay data |
| `lib/db/change_log_repository.dart` | Inserta/consulta/agrupa bitacora, stats, marcar enviado | Critica | cliente/bitacora/ERP sync/dashboard | Bitacora CRS |
| `lib/screens/bitacora_screen.dart` | UI bitacora diaria/semanal/export/share | Media | dashboard/appbar | Reporte operativo |
| `lib/controllers/bitacora_controller.dart` | Carga logs/stats y texto de compartir | Alta | `BitacoraScreen` | Datos bitacora |
| `lib/controllers/bitacora_coordinator.dart` | Share de reporte | Baja | bitacora/erp sync | Compartir |
| `lib/export/bitacora_exporter.dart` | Exporta bitacora XLSX/CSV/TXT | Media | `BitacoraScreen` | Archivos bitacora |
| `lib/screens/erp_sync_screen.dart` | UI movimientos pendientes/enviados, PDF, marcar enviado | Alta | dashboard | Sincronizacion ERP manual |
| `lib/services/operational_movement_service.dart` | Consolida change_log, genera PDF, marca enviado | Critica | `ErpSyncScreen` | Oficio ERP/CRS |
| `lib/import/erp_zip_importer.dart` | Lee ZIP/DB ERP (`CTE_CLIENTE`, pedidos diarios) | Critica | `ImportHelper`, `SalesImportService`, `ErpSelectorScreen` | Entrada ERP |
| `lib/import/import_helper.dart` | Import ERP automatico y Excel clientes | Alta | dashboard/imports | Carga clientes |
| `lib/import/erp_selector_screen.dart` | UI escaneo/seleccion manual ERP | Media | dashboard | Import ERP UI |
| `lib/import/erp_scanner.dart` | Busca archivos ERP en `/storage/emulated/0/froid/backup/` | Media | `ErpSelectorScreen` | Deteccion backups |
| `lib/import/datasources/erp_sqlite_client_data_source.dart` | Data source alterno para db/zip con tabla `clients` | Baja/Media | No se vio uso directo en imports actuales | Codigo posiblemente huérfano |
| `lib/screens/imports_screen.dart` | Menu importaciones | Media | dashboard/select | Entrada imports |
| `lib/services/sales_import_service.dart` | Import CSV ventas, mensual, ventas diarias ERP | Alta | dashboard/imports | Historial comercial |
| `lib/db/sales_history_repository.dart` | Reemplaza historial ventas total/mes | Alta | `SalesImportService` | Recomendaciones/insights |
| `lib/db/daily_sales_repository.dart` | Reemplaza/limpia cache diario | Media | `SalesImportService` | Cache ventas dia |
| `lib/services/recommendation_service.dart` | Pedido sugerido por cliente | Critica comercial | `RecommendationsPage` | Recomendaciones |
| `lib/screens/recommendations_page.dart` | UI pedido sugerido, carrito y resumen | Alta | `ClientInfoPanel` | Pedido sugerido |
| `lib/models/recommendation_item.dart` | DTO recomendacion | Alta | recommendation/order | Contrato sugeridos |
| `lib/services/territory_intelligence_service.dart` | Insights de recompra/oportunidad vecinos | Alta | `InsightsPage` | Insights |
| `lib/screens/insights_page.dart` | UI insights cliente | Media | `ClientInfoPanel` | Insights UI |
| `lib/models/commercial_insight.dart` | DTO insight | Media | insights/card | Contrato insight |
| `lib/models/visit_context.dart` | Contexto cliente/ruta/frecuencia/sesion/posicion | Alta | panel/insights/recommendations | Contexto comercial |
| `lib/services/nearby_customer_service.dart` | Busca clientes cercanos por lat/lng | Alta | insights/recommendations | Oportunidad territorial |
| `lib/services/commercial_rules_service.dart` | Reglas de unidades/familia/oportunidad | Alta | recommendations/insights | Calculo comercial |
| `lib/services/product_name_service.dart` | Formato nombre producto | Media | recommendations/insights | Display producto |
| `lib/services/commercial_cart.dart` | Carrito simple producto->cantidad | Media | recommendations/order | Pedido temporal |
| `lib/screens/order_summary_page.dart` | Resumen pedido + oportunidades promocion | Alta | `RecommendationsPage` | Oportunidades pedido |
| `lib/screens/commercial_access_screen.dart` | Acceso catalogo/promociones | Media | dashboard | Menu comercial |
| `lib/screens/catalog_screen.dart` | UI catalogo con filtros | Media | commercial access | Catalogo UI |
| `lib/services/product_catalog_service.dart` | Descarga/cache catalogo/promociones JSON | Alta | catalog/promotions/order | Catalogo remoto |
| `lib/services/product_catalog_repository.dart` | Repositorio cache catalogo simple | Baja/Media | No se vio uso directo fuerte | Posible duplicidad |
| `lib/services/product_resolver.dart` | Normaliza codigo producto | Baja | Revisar usos futuros | Normalizacion |
| `lib/screens/promotions_screen.dart` | UI extensa de promociones y calculos visuales | Alta | commercial access | Promociones UI |
| `lib/services/promotions/promotion_repository.dart` | Descarga/cache promociones tipadas | Alta | promotions/order | Fuente promociones |
| `lib/services/promotion_parser.dart` | JSON -> modelos Promotion | Alta | `PromotionRepository` | Interpretacion promos |
| `lib/services/promotion_scenario_evaluator.dart` | Evalua promociones aplicadas en carrito | Alta | promociones/order | Beneficios |
| `lib/services/promotions/promotion_opportunity_engine.dart` | Detecta oportunidades de combo/promocion desde carrito | Alta | `OrderSummaryPage` | Oportunidades |
| `lib/services/promotions/promotion_benefit_resolver.dart` | Resolver beneficio regalo | Media | promociones | Beneficios regalo |
| `lib/models/promotions/*.dart` | Modelos promociones | Alta | parser/evaluadores/UI | Contrato promociones |
| `lib/services/offline_map_service.dart` | Descarga tiles por ruta/all routes | Media | mapas/offline | Mapas offline |
| `lib/services/tile_math_service.dart` | Lat/lng -> tiles y bbox | Media | offline map | Cobertura tiles |
| `lib/services/tile_download_service.dart` | HTTP OSM tiles/cache filesystem | Media | offline map/local provider | Tiles |
| `lib/map/local_tile_provider.dart` | Carga tile local si existe, si no red | Media | mapas | Offline/online tiles |
| `lib/screens/offline_maps_screen.dart` | UI descarga mapas offline | Media | dashboard | Mapas offline UI |
| `lib/controllers/offline_maps_controller.dart` | Estado descarga mapas | Media | OfflineMapsScreen | Progreso descarga |
| `lib/export/export_helper.dart` | Export XLSX/CSV/KML/GPX/backup/open/share | Alta | history/clients | Exportaciones |
| `lib/utils/backup_helper.dart` | Copia `atlas.db` a storage externo | Alta | HistoryController | Backups |
| `lib/utils/restore_helper.dart` | Restaura `atlas.db` desde backup | Alta | HistoryController | Restore destructivo |
| `lib/utils/change_log_consolidator.dart` | Consolida cambios | Media | No se detecto uso principal | Posible codigo auxiliar |
| `lib/services/analytics_service.dart` | Query agregada simple | Baja/Media | No se detecto uso directo | Analitica potencial |
| `lib/formatters/customer_insight_formatter.dart` | Formato mensajes CustomerInsight | Baja | No se vio flujo fuerte | Formatter auxiliar |
| `test/*.dart` | Regresiones operativas, seleccion de operacion, widget licencia/dashboard | Media | `flutter test` | Seguridad de cambios |
| `assets/app_icon.png` | Icono app | Baja | launcher/pubspec | Branding |
| `assets/video/splash.mp4` | Video splash | Media | `SplashScreen` | Entrada visual |
| `assets/logos/jarritos.png`, `redcola.png` | Logos PDF operativo | Media | `OperationalMovementService.exportPdf` | PDF |
| `atlas-license-manager/*` | App Python para generar/revocar licencias JSON | Alta operativa externa | Admin manual licencias | Licenciamiento remoto |

## 6. Mapa de relaciones principales

```text
LicenseService
  -> LicenseRepository (HTTP licenses.json)
  -> LicenseCache (SharedPreferences)
  -> DeviceIdService (device_info + crypto)

DashboardController
  -> DashboardCoordinator
  -> ChangeLogRepository (stats)
  -> SalesImportService
  -> RouteImportService

MapScreen
  -> MapScreenController
     -> MapControllerLogic
        -> ClientRepository -> ClientDao -> DatabaseHelper -> clients
        -> SessionRepository -> SessionDao/PointDao -> sessions/points/session_visits
        -> FollowModeService -> ProximityDetectionService
        -> VisitRegistrationService -> DailyTrackingService -> TrackingDao
        -> OperationalLearningService
     -> MapScreenInteractor
     -> MapScreenCoordinator
     -> MapScreenViewState

Clientes
  Add/Edit/ClientsOrdered/TerritorialOrganization
  -> ClientService
     -> DatabaseHelper -> clients
     -> ChangeLogRepository -> change_log
     -> normalizeRouteOrder/updateManualRouteOrder/updateRouteOrderFromVisit

Inteligencia comercial
  ClientInfoPanel
    -> InsightsPage -> TerritoryIntelligenceService -> sales_history + clients + NearbyCustomerService
    -> RecommendationsPage -> RecommendationService -> sales_history + clients + NearbyCustomerService
    -> OrderSummaryPage -> PromotionRepository + ProductCatalogService + PromotionOpportunityEngine

Promociones
  PromotionRepository -> PromotionParser -> models/promotions
  ProductCatalogService -> catalogo_cache.json/promotions_cache.json
  PromotionsScreen -> ProductCatalogService + PromotionRepository + ProductNameService

Importaciones
  ImportsScreen/DashboardController
    -> ImportHelper.importERPAutomatic -> ErpZipImporter -> ClientService.importClients -> clients
    -> SalesImportService.importSalesCsv/importMonthlySalesCsv -> SalesHistoryRepository -> sales_history
    -> SalesImportService.importDailySales -> ErpZipImporter.importDailySales -> DailySalesRepository -> daily_sales_cache
    -> RouteImportService.importRoute -> SessionRepository -> sessions/points

Bitacora/ERP sync
  ClientService -> ChangeLogRepository.insertChangeLog
  BitacoraScreen -> BitacoraController -> ChangeLogRepository
  ErpSyncScreen -> OperationalMovementService -> ChangeLogRepository -> PDF/assets/logos -> mark sent_at
```

## 7. Mapa de funciones del sistema

### Licenciamiento

Archivos: `lib/app/app.dart`, `lib/license/license_gate.dart`, `lib/license/license_service.dart`, `lib/license/license_repository.dart`, `lib/license/license_cache.dart`, `lib/license/device_id_service.dart`, `atlas-license-manager/*`.

Flujo: `App.licenseUrl` -> `LicenseRepository.fetchLicense(token)` -> `LicenseService.getStatusWithRefresh()` -> `LicenseGate._checkLicense()` -> `SplashScreen`/`LicenseScreen`/`LicenseBlockedScreen`.

Entradas: token, `licenses.json` remoto, device id, cache local.  
Salida: pantalla inicial y permisos de acceso.  
Riesgo: alto. Cambiar `DeviceIdService.generate`, `LicenseCache` o `LicenseService.maxTrialSessions` cambia activaciones reales.

### Seleccion de operacion

Archivos: `lib/screens/select_operation_screen.dart`, `lib/services/operation_context_service.dart`, `lib/screens/dashboard_screen.dart`.

Flujo: query `SELECT DISTINCT route, frequency FROM clients` -> usuario elige ruta/frecuencia -> `OperationContextService.setContext` -> `DashboardScreen`.

Riesgo: alto. Muchos reportes y listados filtran por `OperationContextService`.

### Mapa operativo y seguimiento

Archivos: `map_screen.dart`, `follow_operation_screen.dart`, `territorial_edit_screen.dart`, `map_screen_controller.dart`, `map_controller.dart`, `map_screen_interactor.dart`, `session_repository.dart`, `daily_tracking_service.dart`, `visit_registration_service.dart`, `follow_mode_service.dart`, `client_marker_layer.dart`.

Flujo: UI mapa -> `MapScreenController.initLocation()` -> `Geolocator.getPositionStream` -> `MapControllerLogic.onLocationUpdate` -> guarda `points`, detecta cercania, registra visitas -> UI actualiza marcadores/panel.

Entradas: GPS, tabla `clients`, sesiones activas, contexto ruta/frecuencia.  
Salida: puntos GPS, visitas de sesion, visitados del dia, UI de ruta.  
Riesgo: critico. Toca ubicacion, sesiones, orden, visitas.

### Alta/edicion/importacion de clientes

Archivos: `add_client_controller.dart`, `edit_client_controller.dart`, `client_service.dart`, `client_dao.dart`, `change_log_repository.dart`.

Flujo alta: formulario/map tap -> `AddClientController.saveClient` -> `ClientService.insertClient` -> `clients` -> `normalizeRouteOrder` -> `change_log(create_client)`.

Flujo edicion: `EditClientController.saveClient` -> `ClientService.updateClient` -> reordena si cambia ruta/frecuencia/orden -> inserta cambios especificos en `change_log`.

Flujo import: `ImportHelper`/`ErpZipImporter`/Excel -> `ClientService.importClients` -> upsert por `external_id::external_branch_id`.

Riesgo: critico. `ClientService.updateClient` mezcla validacion, reordenamiento y bitacora.

### Recomendaciones inteligentes

Archivos: `client_info_panel.dart`, `recommendations_page.dart`, `recommendation_service.dart`, `recommendation_item.dart`, `commercial_rules_service.dart`, `product_name_service.dart`, `nearby_customer_service.dart`, `order_summary_page.dart`, `commercial_cart.dart`.

Flujo:
```text
ClientInfoPanel -> RecommendationsPage(context)
  -> lee external_id del cliente si falta
  -> RecommendationService.getSuggestedOrder(customerId)
  -> sales_history + clients/nearby
  -> score/frecuencia/consistencia/dueFactor/weekday/territorio
  -> RecommendationItem[]
  -> UI carrito CommercialCart
  -> OrderSummaryPage
```

Entradas: `sales_history`, `clients.external_id`, ubicacion cliente.  
Salida: productos sugeridos y cantidades normalizadas.  
Riesgo: alto. Hay queries por producto y comparacion de IDs ERP.

### Insights comerciales

Archivos: `insights_page.dart`, `territory_intelligence_service.dart`, `commercial_insight.dart`, `commercial_insight_card.dart`, `nearby_customer_service.dart`.

Flujo: `VisitContext.customerId` local -> `clients.external_id` -> historial propio `sales_history` -> productos frecuentes -> vecinos cercanos -> oportunidades no manejadas.

Riesgo: alto comercial; medio tecnico.

### Catalogo

Archivos: `commercial_access_screen.dart`, `catalog_screen.dart`, `product_catalog_service.dart`.

Flujo: `ProductCatalogService.loadCatalog()` -> HTTP GitHub -> cache `catalogo_cache.json` -> UI filtra por marca/familia/query.

Riesgo: medio. Si falla red y no hay cache, catalogo vacio.

### Promociones

Archivos: `promotions_screen.dart`, `promotion_repository.dart`, `promotion_parser.dart`, `promotion_scenario_evaluator.dart`, `promotion_opportunity_engine.dart`, `models/promotions/*`, `order_summary_page.dart`.

Flujo: HTTP promociones JSON -> cache `promociones_cache.json` -> `PromotionParser.parse` -> modelos tipados -> UI promociones / oportunidades de carrito.

Riesgo: alto. Hay dos rutas de carga de promociones: `ProductCatalogService.loadPromotions()` devuelve JSON dinamico y `PromotionRepository.loadPromotions()` devuelve modelos `Promotion`.

### Bitacora y sincronizacion ERP

Archivos: `client_service.dart`, `change_log_repository.dart`, `bitacora_controller.dart`, `bitacora_screen.dart`, `operational_movement_service.dart`, `erp_sync_screen.dart`.

Flujo: cambios cliente -> `change_log` -> consultas diarias/semanales/pendientes -> pantalla bitacora o ERP sync -> export TXT/CSV/XLSX/PDF -> `sent_at`.

Riesgo: critico. Es el puente operacional hacia CRS/ERP.

### Offline maps

Archivos: `offline_map_service.dart`, `tile_math_service.dart`, `tile_download_service.dart`, `local_tile_provider.dart`, `offline_maps_screen.dart`.

Flujo: clientes de ruta -> bounding box -> tiles z/x/y -> descarga OSM a documents/offline_tiles -> `LocalTileProvider` busca local y cae a red.

Riesgo: medio. Dependencia de OSM y storage; puede descargar muchos tiles.

## 8. Flujos de datos

### SQLite -> servicios -> UI

- Clientes: `clients` -> `ClientDao`/`ClientRepository` -> controladores (`MapControllerLogic`, `ClientsOrderedController`, `AuditController`) -> pantallas/widgets.
- Sesiones: `sessions`/`points`/`session_visits` -> `SessionDao`/`PointDao` -> `SessionRepository` -> mapa/history/replay/guide.
- Bitacora: `change_log` -> `ChangeLogRepository` -> `DashboardController`, `BitacoraController`, `OperationalMovementService`.
- Ventas: `sales_history` -> `RecommendationService`/`TerritoryIntelligenceService` -> `RecommendationsPage`/`InsightsPage`.
- Daily cache: `daily_sales_cache` -> actualmente se escribe/exporta desde `SalesImportService`; no se detecto consumo UI comercial fuerte.

### JSON/HTTP -> modelos/widgets

- Licencias: GitHub `licenses.json` -> `LicenseRepository` -> `LicenseService`.
- Catalogo: GitHub `catalogo_nuevo.json` -> `ProductCatalogService` -> `CatalogScreen`, `OrderSummaryPage`.
- Promociones: GitHub `promociones.json` -> `PromotionRepository` -> `PromotionParser` -> `Promotion` models -> `PromotionsScreen`, `OrderSummaryPage`.

### Cache

- `SharedPreferences`: `LicenseCache`.
- Documents directory: `catalogo_cache.json`, `promotions_cache.json`, `promociones_cache.json`, PDF/bitacora exports, offline tiles.
- Android external storage: backups en `/storage/emulated/0/TerritorioAtlas/backups`; daily cache CSV en app external storage `TerritorioAtlas/tablas`.

### Offline/sincronizacion

- Offline real: SQLite + caches JSON + tiles locales.
- Sincronizacion ERP no es automatica bidireccional: se genera reporte/PDF desde `change_log` y se marca `sent_at`. No hay API que envie cambios a ERP; si existe fuera del codigo, no se deduce.

## 9. Funciones criticas por riesgo

### ALTO RIESGO

- `DatabaseHelper._onUpgrade`, `_ensureCriticalSchema`, `_createDB`: schema entero.
- `ClientService.updateClient`, `insertClient`, `deleteClient`, `importClients`, `normalizeRouteOrder`, `updateManualRouteOrder`, `updateRouteOrderFromVisit`: integridad territorial y bitacora.
- `MapControllerLogic.onLocationUpdate`, `initialize`, `startSession`, `stopSession`: GPS/sesiones/visitas.
- `MapScreenController.handleStop`, `handleMapTap`, `moveClient`: cierre de ruta, aprendizaje, ubicacion cliente.
- `ChangeLogRepository.getErpSyncChanges`, `markChangesAsSent`, `getDailyLogs`, `getWeeklyLogs`: reportes operativos.
- `OperationalMovementService.buildReport`, `exportPdf`, `markReportAsSent`: oficio de sincronizacion.
- `RecommendationService.getSuggestedOrder`: calculo comercial central.
- `PromotionParser.parse`, `PromotionOpportunityEngine.evaluate`, `PromotionRepository.loadPromotions`: promociones.

### MEDIO RIESGO

- `SelectOperationScreen.loadOperations/selectOperation`: contexto global.
- `SalesImportService.importSalesCsv/importMonthlySalesCsv/importDailySales`: calidad de ventas.
- `ErpZipImporter._processDb/_processDailyDb`: mapping ERP.
- `RouteImportService.importRoute`: recorridos guia.
- `OfflineMapService.downloadRouteMap`: uso de red/storage.
- `ProductCatalogService.loadCatalog/loadCatalogMap`: catalogo.

### BAJO RIESGO

- Widgets visuales simples (`MapMoveModeBanner`, `MapRouteSelector`, `CommercialInsightCard`).
- `ProductNameService.format`, `ProductResolver.normalizeCode`, modelos simples.
- Tema visual, iconos/assets, salvo PDF/splash.

## 10. Mapa de modificaciones

### SI QUIERO CAMBIAR X, DEBO MODIFICAR...

### Matriz de impacto

| Quiero cambiar | Archivo principal | Archivos secundarios | Riesgo |
|---|---|---|---|
| Logica de recomendaciones | `lib/services/recommendation_service.dart` (`getSuggestedOrder`) | `recommendations_page.dart`, `recommendation_item.dart`, `commercial_rules_service.dart`, `nearby_customer_service.dart` | Alto |
| Cantidades minimas/unidades comerciales | `lib/services/commercial_rules_service.dart` | `recommendation_service.dart`, `territory_intelligence_service.dart`, `promotions_screen.dart` | Alto |
| UI de recomendaciones | `lib/screens/recommendations_page.dart` | `client_info_panel.dart`, `order_summary_page.dart`, `commercial_cart.dart` | Medio |
| Resumen del pedido | `lib/screens/order_summary_page.dart` | `promotion_repository.dart`, `promotion_opportunity_engine.dart`, `commercial_cart.dart` | Alto |
| Promociones JSON/fuente | `lib/services/promotions/promotion_repository.dart` | `promotion_parser.dart`, `ProductCatalogService.loadPromotions` si se conserva duplicidad | Alto |
| Parser de promociones | `lib/services/promotion_parser.dart` | `models/promotions/*`, `promotions_screen.dart`, `order_summary_page.dart` | Alto |
| Oportunidades de promo en carrito | `lib/services/promotions/promotion_opportunity_engine.dart` | `order_summary_page.dart`, `combo_promotion.dart`, catalogo | Alto |
| Pantalla promociones | `lib/screens/promotions_screen.dart` | `ProductCatalogService`, `PromotionRepository`, `ProductNameService` | Medio/Alto |
| Catalogo remoto | `lib/services/product_catalog_service.dart` | `catalog_screen.dart`, `order_summary_page.dart`, `promotions_screen.dart` | Medio |
| Busqueda/filtros catalogo | `lib/screens/catalog_screen.dart` | `ProductCatalogService` | Bajo/Medio |
| Navegacion principal | `lib/controllers/dashboard_coordinator.dart` | `dashboard_controller.dart`, `dashboard_screen.dart`, `select_operation_screen.dart` | Alto |
| Seleccion ruta/frecuencia | `lib/screens/select_operation_screen.dart` | `OperationContextService`, todos los controladores que filtran por contexto | Alto |
| Contexto operativo global | `lib/services/operation_context_service.dart` | `ChangeLogRepository`, `DashboardCoordinator`, mapas, listados, imports de ruta | Alto |
| Schema SQLite | `lib/db/database_helper.dart` | todos los DAO/repositorios/tests/import/export | Critico |
| Queries clientes | `lib/dao/client_dao.dart` | `ClientRepository`, controllers clientes/auditoria/mapa | Alto |
| Alta/edicion cliente | `lib/services/client_service.dart` | add/edit screens, controllers, change_log, tests | Critico |
| Reordenamiento de rutas | `lib/services/client_service.dart` (`normalizeRouteOrder`, `updateManualRouteOrder`, `updateRouteOrderFromVisit`) | `clients_ordered_controller.dart`, `territorial_organization_screen.dart`, `MapScreenController.handleStop` | Critico |
| Mover cliente en mapa | `lib/controllers/map_screen_controller.dart` (`handleMapTap`, `moveClient`) | `ClientService.updateClient`, `MapScreenViewState`, `client_marker_layer.dart` | Alto |
| Deteccion automatica de visitas | `lib/services/follow_mode_service.dart` | `proximity_detection_service.dart`, `MapControllerLogic.onLocationUpdate` | Alto |
| GPS/tracking | `lib/controllers/map_screen_controller.dart`, `lib/controllers/map_controller.dart` | `SessionRepository`, `PointDao`, `Geolocator` | Critico |
| Cierre de ruta/aprendizaje | `lib/controllers/map_screen_controller.dart` (`handleStop`) | `OperationalLearningService`, `ClientService.updateRouteOrderFromVisit` | Alto |
| Bitacora diaria/semanal | `lib/db/change_log_repository.dart` | `bitacora_controller.dart`, `bitacora_screen.dart`, `bitacora_exporter.dart` | Alto |
| PDF/oficio ERP | `lib/services/operational_movement_service.dart` | `erp_sync_screen.dart`, assets logos, `change_log_repository.dart` | Alto |
| Marcar movimientos enviados | `lib/services/operational_movement_service.dart` (`markReportAsSent`) | `ChangeLogRepository.markChangesAsSent`, `ErpSyncScreen` | Alto |
| Importar clientes ERP | `lib/import/erp_zip_importer.dart`, `lib/services/client_service.dart` (`importClients`) | `erp_selector_screen.dart`, `import_helper.dart`, `database_helper.dart` | Critico |
| Importar ventas CSV | `lib/services/sales_import_service.dart` | `sales_history_repository.dart`, recomendaciones/insights | Alto |
| Importar ventas diarias ERP | `lib/services/sales_import_service.dart`, `lib/import/erp_zip_importer.dart` | `daily_sales_repository.dart` | Medio/Alto |
| Importar recorridos KML/KMZ | `lib/services/route_import_service.dart` | `session_repository.dart`, `GuideService`, history/map | Medio |
| Exportar clientes/rutas | `lib/export/export_helper.dart` | `clients_ordered_screen.dart`, `history_controller.dart` | Medio |
| Backup/restore | `lib/utils/backup_helper.dart`, `lib/utils/restore_helper.dart` | `history_controller.dart`, `RestartWidget` | Alto |
| Licencia/trial | `lib/license/license_service.dart` | `license_repository.dart`, `license_cache.dart`, `license_gate.dart`, admin Python | Critico |
| URL licencias | `lib/app/app.dart` (`licenseUrl`) | `LicenseRepository` | Alto |
| Admin de licencias | `atlas-license-manager/core/license_manager.py` | `storage.py`, `ui/main_window.py`, GitHub sync si se usa | Alto |

## 11. Problemas detectados

1. Archivos gigantes con responsabilidades mezcladas:
   - `lib/screens/promotions_screen.dart` (1514 lineas): UI, resolucion de catalogo, textos, calculos comerciales, modelos internos.
   - `lib/services/client_service.dart` (864): CRUD, importacion, validacion, reordenamiento, bitacora.
   - `lib/services/operational_movement_service.dart` (854): consulta/consolidacion, PDF engine manual, assets, marcado enviado.
   - `lib/db/database_helper.dart` (731): schema, migraciones, reparacion, reset.
   - `lib/services/recommendation_service.dart` (710): SQL, scoring, heuristicas y limite de pedido.
   - `lib/db/change_log_repository.dart` (635): queries, agrupacion, textos de reporte, stats.

2. Duplicidad/solapamiento:
   - Promociones se cargan por `ProductCatalogService.loadPromotions()` como JSON dinamico y por `PromotionRepository.loadPromotions()` como modelos tipados.
   - `ProductCatalogRepository` parece solapado con `ProductCatalogService` y no es el camino principal.
   - Ordenamiento de rutas vive en `ClientService`, `RouteOrderService` solo delega, y controllers llaman directo a `ClientService`.
   - Export/backup existe tanto en `ExportHelper.exportDatabaseBackup` como `BackupHelper.backupDatabase`.

3. Acoplamiento alto:
   - `OperationContextService` global filtra `ChangeLogRepository`, dashboard, mapas, listas y reportes. Si queda stale, las pantallas muestran datos incorrectos.
   - `ClientService` inserta `change_log`; cambiar un campo de cliente puede afectar reportes ERP.
   - UI comercial depende de nombres exactos de campos JSON (`id_producto`, `MARCA`, `PRESENTACION`, etc.).

4. Riesgos de integridad:
   - Sin foreign keys.
   - Diferentes tipos para customer IDs entre tablas.
   - Import ERP actualiza clientes por `external_id + external_branch_id`; si el ERP cambia branch id, puede duplicar.
   - `ClientService.deleteClient` no borra `session_visits`, `daily_route_tracking` ni `change_log`; puede dejar referencias historicas huerfanas intencionales o no.

5. Rendimiento:
   - `RecommendationService.getSuggestedOrder` hace queries adicionales dentro del loop por producto y otra query para vecinos.
   - `NearbyCustomerService` probablemente calcula distancia desde todos los clientes filtrados; sin indice espacial.
   - `OfflineMapService.downloadRouteMap` puede disparar muchas descargas segun bbox/zoom.

6. Build/test:
   - `flutter test` crashea por `sqlite3.dll` ya existente en `build/native_assets/windows`. Esto bloquea verificacion automatica hasta limpiar/resolver artefactos.
   - `flutter doctor` advierte que `flutter` en PATH resuelve a `C:\mis programas\tracker_osm\flutter`, no a `D:\flutter\bin`; hay un archivo `flutter` vacio en raiz del proyecto. Riesgo de tooling confuso.

7. Texto/encoding:
   - Hay caracteres mojibake en varios strings/comentarios (`ImportaciÃ³n`, `DirecciÃ³n`, etc.). No rompe logica, pero afecta UI/reportes.

8. Codigo posiblemente no usado:
   - `lib/import/datasources/erp_sqlite_client_data_source.dart`
   - `lib/services/product_catalog_repository.dart`
   - `lib/services/analytics_service.dart`
   - `lib/utils/change_log_consolidator.dart`
   - `lib/formatters/customer_insight_formatter.dart`
   No se puede asegurar que sean basura sin busqueda de usos futura fuera de `lib`; en el codigo analizado no aparecen como ruta principal.

## 12. Recomendaciones

1. No tocar primero `DatabaseHelper`, `ClientService`, `MapControllerLogic`, `MapScreenController`, `ChangeLogRepository` ni `RecommendationService` sin tests dirigidos.
2. Separar `ClientService` en: `ClientMutationService`, `ClientImportService`, `RouteOrderService` real, `ClientChangeLogService`.
3. Separar `promotions_screen.dart`: widgets, presenter/view-model, calculos comerciales, resolucion de catalogo.
4. Unificar promociones: elegir `PromotionRepository + PromotionParser` como fuente tipada, y eliminar/encapsular `ProductCatalogService.loadPromotions` si no se necesita.
5. Crear repositorios para `sales_history` queries comerciales y compartirlos entre `RecommendationService` y `TerritoryIntelligenceService`.
6. Normalizar tipos de IDs ERP: decidir `TEXT` para customer IDs si se deben conservar ceros a la izquierda.
7. Agregar tests para:
   - `ClientService.importClients` con external branch.
   - `ClientService.updateClient` para route/frequency/order/logs.
   - `RecommendationService.getSuggestedOrder` con historial minimo.
   - `PromotionParser` y `PromotionOpportunityEngine`.
   - `ChangeLogRepository.getErpSyncChanges` con contexto activo.
8. Resolver tooling antes de depender de CI local:
   - Quitar/renombrar el archivo raiz `flutter` si interfiere con PATH.
   - Limpiar artefacto `build/native_assets/windows/sqlite3.dll` con aprobacion explicita antes de reintentar tests.
