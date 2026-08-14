# Arquitectura del motor de pedidos TA compatible FROID/FROG

Fecha: 2026-08-13

Alcance: diseno tecnico. Este documento no autoriza implementar codigo Dart,
servicios, modelos, DAOs, pantallas, migraciones ni logica funcional.

Estados permitidos en este documento: `[CONFIRMADO]`, `[DERIVADO]`,
`[PROBABLE]`, `[NO CONFIRMADO]`.

## 1. Principio rector

[CONFIRMADO] FROID/FROG sigue siendo la fuente y consumidor del ecosistema
comercial: descarga la base comercial diaria, mantiene catalogos, precios,
promociones, descuentos, combos, impuestos y ejecuta la sincronizacion normal
con CRS.

[CONFIRMADO] Territorio Atlas no debe convertir `atlas.db` en una copia de la
base comercial FROID/FROG.

[DERIVADO] El motor de pedidos de TA debe ser un motor alternativo de
captura/calculo/persistencia que lee la misma base comercial que FROID y escribe
resultados estructuralmente compatibles con `PED_CLIENTEENC`,
`PED_CLIENTEDET` y tablas auxiliares confirmadas.

[CONFIRMADO] La identidad minima compartida entre TA y FROID/FROG es:

```text
CTECLI_CODIGO_K
CTEDIR_CODIGO_K
```

[CONFIRMADO] `CTEDIR_CODIGO_ENT` aparece en la persistencia de encabezado y
debe contemplarse en el contrato de pedido.

## 2. Arquitectura propuesta

La arquitectura se divide en capas estrictas. La UI no resuelve reglas
comerciales; solo solicita acciones al caso de uso del motor.

```text
UI TA
  lista clientes / mapa / widget cliente
        |
        v
PedidoUseCase
  entrada comun: cliente + direccion + fechas + modo documento
        |
        v
OrderEngineFacade
        |
        +-- CommercialContextResolver
        +-- ProductAvailabilityResolver
        +-- QuantityAndUnitEngine
        +-- PriceEngine
        +-- ComboEngine
        +-- DiscountEngine
        +-- PromotionEngine
        +-- TaxAndRoundingEngine
        +-- OrderValidationEngine
        +-- OrderPersistencePlanner
        |
        v
OrderPersistenceGateway
        |
        v
BD comercial FROID/FROG
  PED_CLIENTEENC / PED_CLIENTEDET / PED_IMPUESTODET / contadores
        |
        v
FROID/FROG sincroniza con CRS
```

[DERIVADO] La fachada (`OrderEngineFacade`) debe exponer operaciones de alto
nivel: cargar contexto, listar productos pedibles, recalcular pedido, validar y
preparar persistencia.

[DERIVADO] Cada submotor debe ser puro en terminos comerciales: recibe contexto
y datos leidos por repositorios, devuelve decisiones/calculos, y no depende de
widgets, mapa, navegacion ni estado visual.

## 3. Modulos y responsabilidades

### 3.1 Seleccion TA y contrato de entrada

Responsabilidad:

- [CONFIRMADO] Recibir la seleccion desde lista, mapa o widget.
- [DERIVADO] Normalizar cualquier origen visual al mismo contrato conceptual:

```text
PedidoContextInput
  CTECLI_CODIGO_K
  CTEDIR_CODIGO_K
  fecha_operacion
  fecha_entrega
  modo_documento
  ruta/UDN si TA ya los conoce
```

- [CONFIRMADO] No cargar portafolios, precios, descuentos, promociones, combos
  ni impuestos en la UI.

Datos desde `atlas.db`:

- [CONFIRMADO] Relacion TA-cliente que permita obtener `CTECLI_CODIGO_K`.
- [CONFIRMADO] Relacion TA-direccion/sucursal que permita obtener
  `CTEDIR_CODIGO_K`.
- [DERIVADO] Datos propios de TA para mapa, visita operativa local o
  enriquecimiento visual, siempre fuera de la regla comercial.

Datos desde BD comercial FROID/FROG:

- [CONFIRMADO] El resto del contexto comercial.

Informacion faltante:

- [NO CONFIRMADO] Esquema final de relacion entre clientes TA existentes y
  multiples direcciones FROID.
- [NO CONFIRMADO] Estrategia tecnica final para ubicar y abrir la BD comercial
  en dispositivo.

### 3.2 CommercialDataAccess

Responsabilidad:

- [DERIVADO] Encapsular acceso read-only y write-plan/write-transaction a la BD
  comercial FROID/FROG sin mezclarla con `atlas.db`.
- [CONFIRMADO] Leer tablas comerciales necesarias para contexto, productos,
  precios, multiplos, descuentos, promociones, combos e impuestos.
- [CONFIRMADO] Escribir solo las estructuras de pedido y auxiliares que FROID
  espera cuando el flujo futuro de persistencia este aprobado.

Tablas de lectura confirmadas o requeridas:

- [CONFIRMADO] `CTE_CLIENTE`
- [CONFIRMADO] `CTE_PROGRAMA`
- [CONFIRMADO] `SYS_VISITA`
- [CONFIRMADO] `PRO_PRODUCTO`
- [CONFIRMADO] `PRO_PORTAFOLIO`
- [CONFIRMADO] `PRO_MULTIPLO`
- [CONFIRMADO] `VTA_PRECIODET`
- [CONFIRMADO] `VTA_DESCUENTOS`
- [CONFIRMADO] `VTA_DSCDETPRO`
- [CONFIRMADO] `VTA_DSCDLP`
- [CONFIRMADO] `DSC_APLICADOCTE`
- [CONFIRMADO] `DSC_APLICADORUT`
- [CONFIRMADO] `VTA_COMBOS`
- [CONFIRMADO] `VTA_PROMOCIONES` y auxiliares, aunque el conjunto completo de
  tablas de promociones sigue abierto.
- [CONFIRMADO] Impuestos de cliente/producto y `PED_IMPUESTODET`.
- [CONFIRMADO] `PED_CLIENTEENC` y `PED_CLIENTEDET`.

Informacion faltante:

- [NO CONFIRMADO] Nombre, ruta, bloqueo, WAL/SHM, permisos y ciclo de vida de la
  BD comercial en dispositivos destino.
- [NO CONFIRMADO] Si TA podra escribir directamente la BD comercial mientras
  FROID/FROG esta instalado/abierto sin conflicto de conexiones.

### 3.3 CommercialContextResolver

Responsabilidad:

- [CONFIRMADO] Transformar `CTECLI_CODIGO_K + CTEDIR_CODIGO_K` en contexto
  comercial.
- [CONFIRMADO] Resolver lista `VTAPRL_CODIGO_K`, portafolio
  `CFGPTF_CODIGO_K`, portafolio prioritario si aplica, credito, canal,
  subcanal, regimen, paquete, patron y flags fiscales/descuentos.
- [CONFIRMADO] Contemplar ruta, UDN y region UDN porque se usan en descuentos y
  filtros.

Salida conceptual:

```text
CommercialContext
  cliente: CTECLI_CODIGO_K
  direccion: CTEDIR_CODIGO_K
  direccionEntrega: CTEDIR_CODIGO_ENT
  listaPrecio: VTAPRL_CODIGO_K
  portafolio: CFGPTF_CODIGO_K
  portafolioPrioritario: CFGPTF_CODIGO_K_PRI
  ruta
  udn
  regionUdn
  credito / diasCredito / estadoCredito
  canal / subcanal / regimen / paquete / patron
  flags fiscales: CTECLI_DSCANTIMP, CTECLI_DESGLOSAIEPS, IVA frontera
```

Informacion faltante:

- [NO CONFIRMADO] Origen exacto de ruta, UDN y region UDN para cada tipo de
  documento.
- [NO CONFIRMADO] Semantica completa de `CTEDIR_CODIGO_ENT` frente a
  `CTEDIR_CODIGO_K`.
- [NO CONFIRMADO] Formula completa/origen de IVA frontera.

### 3.4 ProductAvailabilityResolver

Responsabilidad:

- [CONFIRMADO] Determinar productos pedibles por contexto, no solo por existir
  en `PRO_PRODUCTO`.
- [CONFIRMADO] Cruzar producto con portafolio, precio, unidad/multiplo,
  vigencia y existencia cuando aplique.
- [CONFIRMADO] Usar `PRO_PORTAFOLIO`, `VTA_PRECIODET`, `PRO_MULTIPLO` y
  `PRO_PRODUCTO`.

Salida conceptual:

```text
AvailableProduct
  PRODUC_CODIGO_K
  unidades permitidas
  atributos fiscales/comerciales
  piezas por unidad: PRODUC_PZAXUND
  precio por unidad/lista/vigencia
  flags de existencia/no apto si aplica
```

Informacion faltante:

- [NO CONFIRMADO] Todos los SELECT finales por sobrecarga de productos,
  productos agrupados, productos prioritarios y preventa/autoventa.
- [NO CONFIRMADO] Reglas completas de productos bloqueados/no aptos.

### 3.5 QuantityAndUnitEngine

Responsabilidad:

- [CONFIRMADO] Representar unidad, multiplo, unidad base, piezas y fracciones.
- [CONFIRMADO] Reproducir las formulas principales de `FrCalculoMultiplo` y
  `FrDetalleDocumento` para cantidad comercial/base.

Modelo conceptual:

```text
OrderQuantity
  unidad: PROUND_CODIGO_K
  cantidadUnidadCapturada
  cantidadPiezaCapturada
  multiplo: PROMUL_MULTIPLICA
  multiploFraccion: PROMUL_MULTIPLICAFRACC
  piezasPorUnidad: PRODUC_PZAXUND
  usaFraccion
  usaPeso
  cantidadUnidadBase
  cantidadUnidadVenta
  cantidadComercial
```

Reglas confirmadas:

- [CONFIRMADO] `PROMUL_BLOQUEAMODIF_FRACC == 0` habilita fraccion.
- [CONFIRMADO] La cantidad comercial tiene ramas para peso, unidad base y
  unidad no-base.
- [CONFIRMADO] Si el multiplo no es unidad base, no se aceptan piezas positivas
  por la ruta observada.
- [CONFIRMADO] Persistencia contempla `PEDCTED_CANTSOL_UNI`,
  `PEDCTED_CANTSOL_PZA`, `PEDCTED_CANTMULT` y `PEDCTED_PIEZAS`.

Informacion faltante:

- [NO CONFIRMADO] Rama universal de `PEDCTED_PIEZAS` para KG y variantes de
  documento.
- [NO CONFIRMADO] Donde exactamente la UI de FROID usa `isUsaFraccion()`.

### 3.6 PriceEngine

Responsabilidad:

- [CONFIRMADO] Resolver precio vigente desde `VTA_PRECIODET` por lista,
  producto y unidad.
- [CONFIRMADO] Considerar `VTAPRL_LISTAAIODI` para precio con/sin impuestos
  incluidos.
- [CONFIRMADO] Usar `costoModificado` cuando una regla confirmada lo establezca.
- [CONFIRMADO] Preparar costo lista AI, costo lista DI, costo efectivo y base de
  descuentos/impuestos.

Modelo conceptual:

```text
LinePrice
  listaPrecio: VTAPRL_CODIGO_K
  precioLista
  precioIncluyeImpuestos: VTAPRL_LISTAAIODI == 1
  costoModificado
  costoListaAI
  costoListaDI
  costoEfectivo
```

Informacion faltante:

- [NO CONFIRMADO] Vigencia exacta en cada SELECT de precio.
- [NO CONFIRMADO] Todas las rutas que asignan `costoModificado` fuera de
  combo/precio fijo.

### 3.7 ComboEngine

Responsabilidad:

- [CONFIRMADO] Evaluar combos desde `VTA_COMBOS` y filtros asociados cuando el
  tipo de documento lo use.
- [CONFIRMADO] Evaluar procedencia por cliente mediante filtros.
- [CONFIRMADO] Preparar folio/numero/veces/renglon/precio combo cuando aplique.

Modelo conceptual:

```text
ComboApplication
  folioCombo
  renglonOrigen
  numeroCombo
  vecesCombo
  precioCombo
  productosBloqueados
  filtrosCumplidos
```

Orden:

- [CONFIRMADO] En rama Jarritos observada, `precioCombo` puede alimentar el
  costo antes de descuentos e impuestos.
- [NO CONFIRMADO] No esta probada la universalidad de ese orden para todos los
  documentos.

Informacion faltante:

- [NO CONFIRMADO] Pseudocodigo completo de `JarritosNotaVenta.ValidarCombo()`.
- [NO CONFIRMADO] Reglas completas de bloqueos, rangos y competencia con
  promociones.

### 3.8 DiscountEngine

Responsabilidad:

- [CONFIRMADO] Reproducir `FrResultadoDescuento` como cuatro slots:

```text
slot 0 -> PEDCTED_DESC1 / PEDCTED_DESC1FOL
slot 1 -> PEDCTED_DESC2 / PEDCTED_DESC2FOL
slot 2 -> PEDCTED_DESC3 / PEDCTED_DESC3FOL
slot 3 -> PEDCTED_DESCUND / PEDCTED_DESCUNDFOL
```

- [CONFIRMADO] Evaluar folios contra vigencia, UDN, ruta, cliente, direccion,
  producto/tickets y maximos.
- [CONFIRMADO] Leer `VTA_DESCUENTOS`, `VTA_DSCDETPRO`, `VTA_DSCDLP`,
  `VTA_PRECIODET`, `DSC_APLICADOCTE`, `DSC_APLICADORUT`,
  `PED_CLIENTEENC` y `PED_CLIENTEDET`.
- [CONFIRMADO] Aplicar descuentos secuenciales desc1/desc2/desc3 sobre base
  decreciente.
- [CONFIRMADO] Soportar valor/precio fijo en slot 3.
- [CONFIRMADO] Considerar `USA_MAXPERCENTDESC`, `UDNPAR_MAXPERCENTDESC`,
  `UDNPAR_LISTAPRECIOS_X_DESC` y `LIQPLB_APLULT_DESCVALOR`.

Modelo conceptual:

```text
DiscountResult
  discount1: monto, folio, veces
  discount2: monto, folio, veces
  discount3: monto, folio, veces
  unitOrValueDiscount: monto, folio, veces
  aplicaSolo
  precioFijo
  totalDescuentoAI
  totalDescuentoDI
```

Informacion faltante:

- [NO CONFIRMADO] Semantica comercial completa de todas las columnas
  `VTADEN_*`.
- [NO CONFIRMADO] Prioridad global entre mecanicas distinta del orden observado
  en folios/slots.
- [NO CONFIRMADO] Validacion con bases historicas reales con descuentos
  distintos de cero.

### 3.9 PromotionEngine

Responsabilidad:

- [CONFIRMADO] Preparar compatibilidad con campos `PEDCTED_PROMO*`.
- [CONFIRMADO] Contemplar clases/flujo de promociones candidatas, validacion,
  regalos y grupos.
- [DERIVADO] Mantener promociones separadas del motor de descuentos, pero
  permitir interaccion por folios/contadores cuando la evidencia lo confirme.

Modelo conceptual:

```text
PromotionApplication
  folioPromocion
  numeroPromocion
  cantidadPromocion
  vecesPromocion
  renglonPromocion
  productoRegalo si aplica
```

Informacion faltante:

- [NO CONFIRMADO] Pseudocodigo completo de seleccion, prioridad, exclusion y
  persistencia de regalos.
- [NO CONFIRMADO] Tablas auxiliares completas.
- [NO CONFIRMADO] Casos reales de promociones/regalos.

### 3.10 TaxAndRoundingEngine

Responsabilidad:

- [CONFIRMADO] Calcular impuestos despues de descuentos en la ruta comun
  observada.
- [CONFIRMADO] Cruzar impuestos de producto y cliente; si falta impuesto de
  cliente para un impuesto de producto, FROID lanza error.
- [CONFIRMADO] Preparar `PEDCTED_IMPUESTO`, `PEDCTED_IMPUESTO_UNI`,
  `PEDCTED_IMPUESTODET`, `PEDCTED_IVA`, `PRODUC_IEPSVALOR`,
  `PEDCTED_IVARET`, `PEDCTED_IVARETTIPO`, `PEDCTED_IMPUESTOS` y
  `PED_IMPUESTODET`.
- [CONFIRMADO] Usar redondeo `HALF_UP` en `getPresicion` y
  `FrConvert.getPresicion2/4/6`.

Modelo conceptual:

```text
TaxBreakdown
  impuestoTotalLinea
  impuestoUnitario
  iva
  iepsPorcentaje
  iepsValor
  ivaRetenido
  tipoIvaRetenido
  impuestoDetalle
```

Informacion faltante:

- [NO CONFIRMADO] Significado nominal de codigos fiscales como
  `tipoIvaRetenido` y `eTipoImpuesto`.
- [NO CONFIRMADO] Origen completo de IVA frontera.
- [NO CONFIRMADO] Rounding exacto de `doublePrecision` cuando no fija modo.

### 3.11 OrderValidationEngine

Responsabilidad:

- [CONFIRMADO] Centralizar validaciones locales antes de persistir.
- [DERIVADO] Clasificar validaciones como bloqueantes o informativas sin que la
  UI conozca reglas comerciales.

Validaciones contempladas:

- [CONFIRMADO] Producto pedible por contexto.
- [CONFIRMADO] Producto/unidad/multiplo/cantidad.
- [CONFIRMADO] Existencia/no apto cuando aplique.
- [CONFIRMADO] Descuentos, combos, promociones e impuestos segun submotores.
- [CONFIRMADO] Documento valido antes de guardar.

Informacion faltante:

- [NO CONFIRMADO] Matriz final de validaciones bloqueantes/informativas.
- [NO CONFIRMADO] Validacion exacta de total minimo/maximo de preventa.

### 3.12 OrderPersistencePlanner y OrderPersistenceGateway

Responsabilidad:

- [CONFIRMADO] Producir persistencia equivalente a `PED_CLIENTEENC` y
  `PED_CLIENTEDET`.
- [CONFIRMADO] Mantener atomicidad: encabezado, detalles, impuestos,
  promociones y contadores no deben quedar parcialmente guardados.
- [CONFIRMADO] Inicializar el pedido local como pendiente para sincronizacion
  (`PEDCTE_ENVIADO=0` o equivalente observado).
- [DERIVADO] En edicion, reemplazar detalles de forma compatible con las rutas
  FROID observadas, sin borrar pedidos enviados salvo regla confirmada.

Encabezado conceptual:

```text
OrderHeader
  PEDCTE_SERIE_K
  PEDCTE_FOLIO_K
  SYSVIS_FOLIO_K
  CTECLI_CODIGO_K
  CTEDIR_CODIGO_K
  CTEDIR_CODIGO_ENT
  PEDCTE_FECHAVTA
  PEDCTE_FECHAPRO
  PEDCTE_FECHAENT
  VTAPRL_CODIGO_K
  CFGPTF_CODIGO_K
  PEDCTE_TOTAL
  PEDCTE_IMPUESTOS
  PEDCTE_DESCUENTOS
  PEDCTE_CREDDIAS
  PEDCTE_ENVIADO
  PEDCTE_REFERENCIA
  PEDCTE_ESTADO
  PEDCTE_MAQEDO
  observaciones / OC / recepcion si aplica
```

Detalle conceptual:

```text
OrderLine
  renglon
  PRODUC_CODIGO_K
  PROUND_CODIGO_K
  cantidad: OrderQuantity
  precio: LinePrice
  descuentos: DiscountResult
  promocion: PromotionApplication
  combo: ComboApplication
  impuestos: TaxBreakdown
  PEDCTED_TOTAL
  tipoVenta / procedencia si aplica
```

Informacion faltante:

- [NO CONFIRMADO] Campos obligatorios completos por tipo de documento.
- [NO CONFIRMADO] Folios, series, estados y transiciones completas.
- [NO CONFIRMADO] Secuencia exacta de rollback/errores por `guardarDocumento()`
  y `guardarVisita()`.

### 3.13 SyncCompatibilityBoundary

Responsabilidad:

- [CONFIRMADO] No implementar CRS dentro de TA.
- [CONFIRMADO] Dejar el pedido local en las estructuras que FROID/FROG ya toma
  para armar dataset hacia CRS.
- [CONFIRMADO] FROID usa `EnvioParcial`, `FrBinaryConnector` y
  `CSRunDataSetTaskScript` en la frontera observada; no envia una copia SQLite
  completa.

Informacion faltante:

- [NO CONFIRMADO] Reglas internas CRS.
- [NO CONFIRMADO] Validaciones remotas, recalculos remotos, reintentos y
  protocolo completo de errores.

## 4. Flujo de datos objetivo

```text
1. UI selecciona cliente desde lista/mapa/widget
2. UI entrega CTECLI_CODIGO_K + CTEDIR_CODIGO_K al caso de uso
3. CommercialContextResolver lee CTE_CLIENTE/visita/programa/contexto
4. ProductAvailabilityResolver lista productos pedibles
5. QuantityAndUnitEngine normaliza unidad, multiplo, piezas y cantidad
6. PriceEngine resuelve precio lista AI/DI y costo efectivo
7. ComboEngine evalua combos si el documento/rama lo permite
8. DiscountEngine evalua folios, slots, listas por descuento y contadores
9. PromotionEngine evalua promociones/regalos cuando este confirmado
10. TaxAndRoundingEngine calcula impuestos y redondeos
11. OrderValidationEngine valida documento y lineas
12. OrderPersistencePlanner genera plan de escritura FROID-compatible
13. OrderPersistenceGateway guarda transaccionalmente
14. FROID/FROG toma pendientes y sincroniza con CRS
```

## 5. Dependencias entre modulos

```text
PedidoUseCase
  -> OrderEngineFacade

OrderEngineFacade
  -> CommercialContextResolver
  -> ProductAvailabilityResolver
  -> QuantityAndUnitEngine
  -> PriceEngine
  -> ComboEngine
  -> DiscountEngine
  -> PromotionEngine
  -> TaxAndRoundingEngine
  -> OrderValidationEngine
  -> OrderPersistencePlanner

CommercialContextResolver
  -> CommercialDataAccess
  -> AtlasIdentityRepository

ProductAvailabilityResolver
  -> CommercialDataAccess
  -> CommercialContext

QuantityAndUnitEngine
  -> Product + Multiplo + LineInput

PriceEngine
  -> CommercialDataAccess
  -> CommercialContext + Product + Unit + Date

ComboEngine
  -> CommercialDataAccess
  -> CommercialContext + OrderDraft + Tickets

DiscountEngine
  -> CommercialDataAccess
  -> CommercialContext + OrderDraft + Tickets + Price

PromotionEngine
  -> CommercialDataAccess
  -> CommercialContext + OrderDraft + Tickets

TaxAndRoundingEngine
  -> CommercialDataAccess
  -> CommercialContext + Product + Price + Discount

OrderValidationEngine
  -> Results from all subengines

OrderPersistencePlanner
  -> CalculatedOrder
  -> mapping PED_CLIENTEENC/PED_CLIENTEDET/PED_IMPUESTODET/contadores

OrderPersistenceGateway
  -> CommercialDataAccess write transaction
```

Regla de dependencia:

- [DERIVADO] Las dependencias apuntan hacia datos y reglas comerciales, nunca
  hacia widgets.
- [DERIVADO] Los submotores no deben llamar directamente a pantallas ni al mapa.
- [DERIVADO] La persistencia no debe decidir reglas comerciales; solo debe
  materializar un pedido ya calculado y validado.

## 6. Fuentes de datos

### Desde atlas.db

- [CONFIRMADO] Identidad/relacion propia de TA con cliente comercial.
- [CONFIRMADO] Datos enriquecidos de TA usados por lista, mapa o widget.
- [DERIVADO] Estado de UI, seleccion, cache visual y datos operativos propios
  de TA que no sean fuente de verdad comercial.

### Desde BD comercial FROID/FROG

- [CONFIRMADO] Clientes/direcciones: `CTE_CLIENTE`.
- [CONFIRMADO] Contexto operativo: `CTE_PROGRAMA`, `SYS_VISITA`, ruta, UDN,
  region.
- [CONFIRMADO] Catalogo y disponibilidad: `PRO_PRODUCTO`, `PRO_PORTAFOLIO`,
  `PRO_MULTIPLO`, `VTA_PRECIODET`.
- [CONFIRMADO] Descuentos: `VTA_DESCUENTOS`, `VTA_DSCDETPRO`, `VTA_DSCDLP`,
  `DSC_APLICADOCTE`, `DSC_APLICADORUT`.
- [CONFIRMADO] Combos: `VTA_COMBOS` y filtros asociados.
- [CONFIRMADO] Promociones: `VTA_PROMOCIONES` y auxiliares confirmadas/parciales.
- [CONFIRMADO] Impuestos: impuestos cliente/producto y `PED_IMPUESTODET`.
- [CONFIRMADO] Pedido: `PED_CLIENTEENC`, `PED_CLIENTEDET`.

### No permitido como fuente de verdad

- [CONFIRMADO] Reglas comerciales codificadas en UI TA.
- [CONFIRMADO] Catalogos comerciales copiados a `atlas.db`.
- [CONFIRMADO] Traduccion linea por linea de clases Java/Smali FROID a Dart.
- [NO CONFIRMADO] Cualquier regla inferida por intuicion sin evidencia.

## 7. Representacion interna del pedido

[DERIVADO] El motor debe trabajar con modelos conceptuales propios de TA, no
con clases copiadas de FROID.

```text
OrderDraft
  input: PedidoContextInput
  context: CommercialContext
  lines: List<OrderLineDraft>
  documentMode
  operationDate
  deliveryDate

CalculatedOrder
  header: OrderHeader
  lines: List<OrderLine>
  totals: OrderTotals
  persistencePlan: OrderPersistencePlan
  validationResult

OrderLineDraft
  productCode
  unitCode
  quantityUnit
  quantityPiece

OrderTotals
  subtotalAI
  subtotalDI
  discounts
  taxes
  total
```

[DERIVADO] `OrderDraft` permite recalcular desde cero si cambia cliente,
direccion, fecha, producto, unidad o cantidad.

[DERIVADO] `CalculatedOrder` es el unico objeto apto para persistencia.

## 8. Como la UI queda aislada de reglas comerciales

[DERIVADO] Lista, mapa y widget deben compartir un mismo adaptador de seleccion
que produzca `PedidoContextInput`.

[DERIVADO] La UI puede mostrar productos, cantidades, totales y errores, pero
no debe decidir:

- lista de precios;
- portafolio;
- producto pedible;
- multiplo;
- precio;
- combo;
- descuento;
- promocion;
- impuesto;
- redondeo;
- estado persistible.

[DERIVADO] Las respuestas del motor deben ser objetos de resultado:

```text
CommercialContextResult
AvailableProductsResult
RecalculatedOrderResult
ValidationResult
PersistencePlanResult
```

[DERIVADO] Esos resultados deben incluir mensajes/errores para UI, pero la
causa comercial debe permanecer en el submotor correspondiente.

## 9. Persistencia compatible con FROID

[CONFIRMADO] La salida final debe materializar datos equivalentes a
`PED_CLIENTEENC` y `PED_CLIENTEDET`.

[CONFIRMADO] El detalle debe contener cantidades, costos, descuentos,
promociones, combos, impuestos y total.

[CONFIRMADO] El encabezado debe contener cliente, direccion, direccion entrega,
visita, lista, portafolio, fechas, totales, estado y marca de enviado.

[DERIVADO] TA debe construir un `OrderPersistencePlan` antes de escribir:

```text
OrderPersistencePlan
  headerInsertOrUpdate
  detailDeleteOnEdit si aplica
  detailRows
  taxDetailRows
  promotionRows si aplica
  discountCounterUpdates
  syncPendingState
  transactionBoundary
```

[CONFIRMADO] La escritura futura debe ser transaccional.

[NO CONFIRMADO] No se debe implementar escritura hasta cerrar campos
obligatorios completos, series/folios/estados y reglas de edicion.

## 10. Compatibilidad posterior con FROID/CRS

[CONFIRMADO] TA no debe sincronizar directamente con CRS en esta arquitectura
inicial.

[CONFIRMADO] La compatibilidad se logra dejando pedidos locales pendientes para
que FROID/FROG los procese por su flujo normal.

[DERIVADO] La prueba de compatibilidad final no es solo que existan filas; el
pedido creado por TA debe ser seleccionable por el flujo de envio de FROID y
mantener equivalencia de campos frente a un pedido creado por FROID.

[NO CONFIRMADO] CRS puede aplicar validaciones o recalculos no visibles en el
APK. TA no debe inventar esa logica.

## 11. Partes suficientemente confirmadas para implementar despues

- [CONFIRMADO] Contrato de identidad: `CTECLI_CODIGO_K + CTEDIR_CODIGO_K`.
- [CONFIRMADO] Separacion `atlas.db` vs BD comercial FROID/FROG.
- [CONFIRMADO] Resolucion de lista y portafolio desde contexto
  cliente/direccion.
- [CONFIRMADO] Producto pedible depende de portafolio/lista/precio/multiplo.
- [CONFIRMADO] Carga principal de `PRO_MULTIPLO` y conversiones base de
  cantidad.
- [CONFIRMADO] Precio desde `VTA_PRECIODET` y bandera `VTAPRL_LISTAAIODI`.
- [CONFIRMADO] Orden comun precio -> descuentos -> impuestos.
- [CONFIRMADO] Slots de descuento y mapeo a campos `PEDCTED_DESC*`.
- [CONFIRMADO] Descuentos porcentuales secuenciales sobre base decreciente.
- [CONFIRMADO] Contadores `DSC_APLICADOCTE` y `DSC_APLICADORUT`.
- [CONFIRMADO] Redondeo `HALF_UP` en `getPresicion` y `getPresicion2/4/6`.
- [CONFIRMADO] Existencia de persistencia `PED_CLIENTEENC` y
  `PED_CLIENTEDET`.
- [CONFIRMADO] Frontera de sincronizacion FROID/CRS por dataset, no copia
  SQLite completa.

## 12. Partes derivadas

- [DERIVADO] El motor debe ser puro y testeable, desacoplado de UI y de mapa.
- [DERIVADO] Cualquier seleccion visual puede alimentar el mismo motor si entrega
  el mismo `PedidoContextInput`.
- [DERIVADO] `PRODUC_PZAXUND` representa piezas por unidad para convertir
  fracciones.
- [DERIVADO] `OrderDraft` debe recalcularse desde cero ante cambios de contexto
  o linea.
- [DERIVADO] Persistencia debe planearse antes de escribir, para poder comparar
  contra FROID y ejecutar transaccion atomica.
- [DERIVADO] Promociones y descuentos pueden interactuar por folios/contadores,
  pero no se confirma exclusion global.

## 13. Partes probables

- [PROBABLE] `precioCombo` entra como `costoModificado` antes de descuentos e
  impuestos fuera de la rama Jarritos, pero no se debe universalizar sin mas
  evidencia.
- [PROBABLE] Documentos que comparten `FrDetalleDocumento` mantienen formulas de
  detalle similares si no las sobreescriben.
- [PROBABLE] La estructura modular permitira implementar por etapas sin romper
  compatibilidad, siempre que cada etapa se valide con pedidos reales.

## 14. Partes no confirmadas

- [NO CONFIRMADO] Ubicacion, permisos, bloqueo y ciclo de vida de la BD
  comercial en equipos reales.
- [NO CONFIRMADO] Campos obligatorios completos por tipo de documento.
- [NO CONFIRMADO] Series, folios, estados y transiciones finales.
- [NO CONFIRMADO] Reglas completas de promociones y regalos.
- [NO CONFIRMADO] Reglas universales de combos.
- [NO CONFIRMADO] Prioridad/exclusion global entre combos, descuentos y
  promociones.
- [NO CONFIRMADO] Formula completa de IVA frontera y significado nominal de
  codigos fiscales.
- [NO CONFIRMADO] Rounding exacto de `doublePrecision` sin modo explicito.
- [NO CONFIRMADO] `PEDCTED_PIEZAS` universal en KG y variantes.
- [NO CONFIRMADO] Validaciones remotas CRS.
- [NO CONFIRMADO] Equivalencia con bases historicas reales para casos con
  descuentos, promociones, combos, IEPS, retenciones, IVA frontera,
  cancelaciones, ediciones y pedidos enviados.

## 15. Riesgos tecnicos

- [CONFIRMADO] Una copia comercial dentro de `atlas.db` romperia el limite de
  responsabilidad definido.
- [DERIVADO] Escribir directamente en la BD comercial sin conocer bloqueo,
  transacciones y ciclo de vida puede corromper o dejar inconsistente el flujo
  FROID/FROG.
- [DERIVADO] Implementar UI antes del motor puede duplicar reglas comerciales en
  widgets.
- [DERIVADO] Implementar descuentos/promociones/combos por intuicion crearia
  pedidos que parecen validos en TA pero no equivalentes para FROID/CRS.
- [NO CONFIRMADO] CRS podria rechazar pedidos por campos auxiliares aun no
  documentados.

## 16. Orden recomendado de implementacion futura

1. [DERIVADO] `CommercialDataAccess` read-only y detector de BD comercial.
2. [DERIVADO] `AtlasIdentityRepository` para resolver cliente TA ->
   `CTECLI_CODIGO_K + CTEDIR_CODIGO_K`.
3. [DERIVADO] `CommercialContextResolver` con pruebas contra BD real.
4. [DERIVADO] `ProductAvailabilityResolver` para producto pedible por
   portafolio/lista/multiplo/precio.
5. [DERIVADO] `QuantityAndUnitEngine`.
6. [DERIVADO] `PriceEngine` AI/DI.
7. [DERIVADO] `TaxAndRoundingEngine` ruta comun, todavia con casos controlados.
8. [DERIVADO] `DiscountEngine` basico confirmado: slots, secuencia,
   contadores, maximos y listas por descuento.
9. [DERIVADO] `OrderValidationEngine`.
10. [DERIVADO] `OrderPersistencePlanner` sin escribir todavia, comparando planes
    contra pedidos FROID reales.
11. [DERIVADO] `OrderPersistenceGateway` transaccional, solo cuando campos,
    folios y estados esten cerrados.
12. [DERIVADO] `ComboEngine` y `PromotionEngine` por etapas, despues de casos
    reales.
13. [DERIVADO] Pruebas de compatibilidad con FROID/FROG tomando pedidos
    pendientes y sincronizando por su flujo normal.

## 17. Primer modulo recomendado

[DERIVADO] El primer modulo a implementar, cuando se apruebe esta arquitectura,
debe ser `CommercialDataAccess` en modo read-only junto con
`CommercialContextResolver`.

Justificacion:

- [CONFIRMADO] Todo el motor depende de resolver correctamente
  `CTECLI_CODIGO_K + CTEDIR_CODIGO_K` hacia lista, portafolio, ruta/UDN,
  credito y flags.
- [DERIVADO] Sin contexto comercial correcto, cualquier calculo posterior puede
  ser numericamente correcto pero aplicado al portafolio/lista equivocados.
- [DERIVADO] Read-only permite validar paridad de contexto contra FROID sin
  riesgo de escribir pedidos incompletos.

## 18. Criterio de avance a implementacion

Antes de escribir codigo funcional, debe existir aprobacion explicita sobre:

- [NO CONFIRMADO] Ruta tecnica de acceso a la BD comercial.
- [NO CONFIRMADO] Contrato de identidad TA -> FROID para clientes con multiples
  direcciones.
- [NO CONFIRMADO] Dataset historico minimo para comparar contexto, productos,
  precios, cantidades, impuestos y persistencia.
- [NO CONFIRMADO] Alcance inicial de combos/promociones: implementar exacto,
  diferir o bloquear pedidos que dependan de ellos.

