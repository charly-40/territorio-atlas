# Mapa inicial de datos FROID/FROG

Este mapa documenta tablas y relaciones conocidas hasta ahora. Debe ampliarse solo con evidencia directa de codigo decompilado, SQL, bases historicas o documentacion de ingenieria inversa.

## CTE_CLIENTE

- Proposito conocido: [CONFIRMADO] Catalogo comercial de clientes.
- Campos relevantes: [CONFIRMADO] `CTECLI_CODIGO_K`; [CONFIRMADO] relacion con direccion/sucursal mediante `CTEDIR_CODIGO_K`.
- Relacion: [CONFIRMADO] Es punto de entrada para resolver el contexto comercial del cliente.
- Evidencia disponible: [CONFIRMADO] Identidad comercial confirmada por investigacion: `CTECLI_CODIGO_K` y `CTEDIR_CODIGO_K`.

## CTE_IMPUESTO

- Proposito conocido: [CONFIRMADO] Informacion de impuestos asociada al contexto comercial.
- Campos relevantes: [NO CONFIRMADO] Pendiente identificar campos obligatorios y relacion exacta con cliente, producto o pedido.
- Relacion: [PROBABLE] Participa en el calculo fiscal de partidas o totales.
- Evidencia disponible: [CONFIRMADO] Tabla identificada como parte del conjunto comercial investigado.

## PRO_PRODUCTO

- Proposito conocido: [CONFIRMADO] Catalogo comercial de productos.
- Campos relevantes: [NO CONFIRMADO] Pendiente documentar llaves, descripcion, unidad base, estado y atributos fiscales.
- Relacion: [CONFIRMADO] Alimenta las partidas de pedido y se cruza con portafolio, precios, multiplos, descuentos, promociones, combos e impuestos.
- Evidencia disponible: [CONFIRMADO] Tabla identificada como parte del conjunto comercial investigado.

## PRO_PORTAFOLIO

- Proposito conocido: [CONFIRMADO] Define disponibilidad comercial de productos segun contexto.
- Campos relevantes: [NO CONFIRMADO] Pendiente documentar llaves y filtros exactos.
- Relacion: [PROBABLE] Limita productos disponibles para cliente/ruta/lista/canal u otro contexto comercial.
- Evidencia disponible: [CONFIRMADO] Tabla identificada como parte del conjunto comercial investigado.

## PRO_MULTIPLO

- Proposito conocido: [CONFIRMADO] Define multiplos y equivalencias de unidad/cantidad.
- Campos relevantes: [NO CONFIRMADO] Pendiente documentar unidad, factor, piezas, fracciones y producto asociado.
- Relacion: [CONFIRMADO] Interviene en el calculo de cantidad efectiva y seleccion de unidad.
- Evidencia disponible: [CONFIRMADO] Tabla identificada como parte del conjunto comercial investigado.

## VTA_PRECIODET

- Proposito conocido: [CONFIRMADO] Detalle de precios comerciales vigentes.
- Campos relevantes: [NO CONFIRMADO] Pendiente documentar llaves de producto, lista, unidad, vigencia y precio.
- Relacion: [CONFIRMADO] Resuelve precio vigente dentro del contexto comercial.
- Evidencia disponible: [CONFIRMADO] Tabla identificada como parte del conjunto comercial investigado.

## VTA_DESCUENTOS

- Proposito conocido: [CONFIRMADO] Reglas o datos de descuentos comerciales.
- Campos relevantes: [NO CONFIRMADO] Pendiente identificar condiciones, prioridades, acumulacion, exclusiones y vigencias.
- Relacion: [CONFIRMADO] Participa en el calculo de descuentos de pedido o partida.
- Evidencia disponible: [CONFIRMADO] Tabla identificada como parte del conjunto comercial investigado.

## VTA_PROMOCIONES

- Proposito conocido: [CONFIRMADO] Reglas o datos de promociones comerciales.
- Campos relevantes: [NO CONFIRMADO] Pendiente identificar tipo de promocion, condiciones, beneficios, vigencia y prioridad.
- Relacion: [CONFIRMADO] Participa en el calculo/promocion de pedidos o partidas.
- Evidencia disponible: [CONFIRMADO] Tabla identificada como parte del conjunto comercial investigado.

## VTA_FILTROSPROMO

- Proposito conocido: [CONFIRMADO] Filtros aplicables a promociones.
- Campos relevantes: [NO CONFIRMADO] Pendiente documentar campos de segmentacion y relacion exacta con `VTA_PROMOCIONES`.
- Relacion: [PROBABLE] Determina cuando una promocion aplica al cliente, producto, lista, ruta u otro contexto.
- Evidencia disponible: [CONFIRMADO] Tabla identificada como parte del conjunto comercial investigado.

## VTA_COMBOS

- Proposito conocido: [CONFIRMADO] Reglas o datos de combos comerciales.
- Campos relevantes: [NO CONFIRMADO] Pendiente identificar componentes, condiciones, beneficios, vigencia y prioridad.
- Relacion: [CONFIRMADO] Participa en calculos comerciales cuando el pedido cumple condiciones de combo.
- Evidencia disponible: [CONFIRMADO] Tabla identificada como parte del conjunto comercial investigado.

## VTA_FILTROS_COMBOS

- Proposito conocido: [CONFIRMADO] Filtros aplicables a combos.
- Campos relevantes: [NO CONFIRMADO] Pendiente documentar campos de segmentacion y relacion exacta con `VTA_COMBOS`.
- Relacion: [PROBABLE] Determina cuando un combo aplica al cliente, producto, lista, ruta u otro contexto.
- Evidencia disponible: [CONFIRMADO] Tabla identificada como parte del conjunto comercial investigado.

## PED_CLIENTEENC

- Proposito conocido: [CONFIRMADO] Encabezado de pedido de cliente.
- Campos relevantes: [CONFIRMADO] Debe relacionarse con `CTECLI_CODIGO_K` y `CTEDIR_CODIGO_K`; [NO CONFIRMADO] faltan folio, fechas, estado, vendedor/ruta, totales y marcas de sincronizacion.
- Relacion: [CONFIRMADO] Estructura de salida esperada del motor; se relaciona con `PED_CLIENTEDET`.
- Evidencia disponible: [CONFIRMADO] Tabla identificada como destino estructural del pedido.

## PED_CLIENTEDET

- Proposito conocido: [CONFIRMADO] Detalle de partidas del pedido de cliente.
- Campos relevantes: [NO CONFIRMADO] Pendiente confirmar producto, unidad, cantidad, piezas/fraccion, precio, descuentos, promociones, combos, impuestos y totales por linea.
- Relacion: [CONFIRMADO] Depende de `PED_CLIENTEENC` y representa productos capturados/calculados.
- Evidencia disponible: [CONFIRMADO] Tabla identificada como destino estructural del pedido.

## SYS_VISITA

- Proposito conocido: [CONFIRMADO] Informacion de visita/sesion operativa en FROID/FROG.
- Campos relevantes: [NO CONFIRMADO] Pendiente confirmar llaves, fecha, cliente, direccion, ruta, estado y relacion con pedido.
- Relacion: [PROBABLE] Puede participar en el contexto de captura, folio, auditoria o sincronizacion del pedido.
- Evidencia disponible: [CONFIRMADO] Tabla identificada como parte del conjunto investigado; [NO CONFIRMADO] falta su papel exacto en la persistencia final de pedidos.
