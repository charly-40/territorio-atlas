# Pendientes antes de implementar el motor de pedidos

Esta lista registra incognitas que no deben resolverse por intuicion. Cada punto requiere evidencia directa o decision explicita antes de convertirse en codigo funcional de TA.

## Reglas comerciales

- [NO CONFIRMADO] Reglas completas de descuentos.
- [NO CONFIRMADO] Orden de aplicacion de descuentos frente a promociones, combos e impuestos.
- [NO CONFIRMADO] Acumulacion, exclusion y prioridad entre descuentos.
- [NO CONFIRMADO] Todas las variantes de promociones.
- [NO CONFIRMADO] Filtros completos de promociones por cliente, direccion, producto, ruta, lista, canal u otro contexto.
- [NO CONFIRMADO] Todas las variantes de combos.
- [NO CONFIRMADO] Filtros completos de combos.
- [NO CONFIRMADO] Reglas de redondeo por linea, subtotal, impuesto y total.
- [NO CONFIRMADO] Reglas fiscales exactas y relacion final de `CTE_IMPUESTO`.

## Producto, unidad y cantidad

- [NO CONFIRMADO] Unidades distintas de `CAJ`.
- [NO CONFIRMADO] Reglas de piezas/fracciones.
- [NO CONFIRMADO] Conversiones exactas usando `PRO_MULTIPLO`.
- [NO CONFIRMADO] Validacion final de portafolio.
- [NO CONFIRMADO] Manejo de productos inactivos, bloqueados, fuera de lista o fuera de vigencia.

## Persistencia de pedido

- [NO CONFIRMADO] Campos obligatorios completos de `PED_CLIENTEENC`.
- [NO CONFIRMADO] Campos obligatorios completos de `PED_CLIENTEDET`.
- [NO CONFIRMADO] Folios, consecutivos y origen del pedido.
- [NO CONFIRMADO] Estados de pedido antes de sincronizar.
- [NO CONFIRMADO] Marcas de auditoria, usuario, ruta, dispositivo y visita.
- [NO CONFIRMADO] Relacion exacta entre `SYS_VISITA` y pedidos.
- [NO CONFIRMADO] Datos minimos para que FROID/FROG acepte y sincronice un pedido creado por TA.

## CRS, retencion y purga

- [NO CONFIRMADO] Comportamiento exacto de CRS al sincronizar pedidos generados localmente.
- [NO CONFIRMADO] Mecanismo exacto de retencion/purga de pedidos, visitas y datos auxiliares.
- [NO CONFIRMADO] Que tablas auxiliares se actualizan durante captura o envio de pedidos.
- [NO CONFIRMADO] Si existen triggers, bitacoras, colas o marcas adicionales obligatorias.

## Evidencia pendiente

- [NO CONFIRMADO] Partes del codigo decompilado todavia incompletas.
- [NO CONFIRMADO] Validacion con bases historicas reales y pedidos reales.
- [NO CONFIRMADO] Comparacion campo por campo entre un pedido generado por FROID/FROG y el futuro pedido generado por TA.
- [NO CONFIRMADO] Ubicacion exacta y permisos de acceso a la base comercial en dispositivos destino.
- [NO CONFIRMADO] Estrategia tecnica final para acceder a la base comercial sin mezclarla con `atlas.db`.

## Criterio de cierre

Un pendiente solo debe cerrarse cuando exista:

- evidencia directa en codigo FROID/FROG decompilado;
- evidencia directa en SQL o base historica;
- comparacion contra un pedido real;
- o decision explicita de diseno aprobada y documentada.
