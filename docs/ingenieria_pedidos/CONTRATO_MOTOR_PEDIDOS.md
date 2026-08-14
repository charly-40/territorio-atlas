# Contrato inicial del motor de pedidos

Este contrato describe la primera especificacion del motor de pedidos de Territorio Atlas. No define clases Dart ni implementacion. Todo punto que no este demostrado debe permanecer fuera del codigo funcional hasta confirmarse.

## Entradas

[CONFIRMADO] El motor debe recibir la identidad comercial del cliente:

- `CTECLI_CODIGO_K`
- `CTEDIR_CODIGO_K`

[CONFIRMADO] El motor debe operar con una fecha de operacion y/o entrega.

[CONFIRMADO] El motor debe resolver el contexto comercial del cliente contra la base mantenida por FROID/FROG.

[CONFIRMADO] Para capturar partidas se requiere:

- producto;
- unidad;
- cantidad;
- piezas o fraccion cuando corresponda.

[NO CONFIRMADO] Falta cerrar la representacion exacta de fecha de operacion, fecha de entrega, hora, ruta, vendedor, visita, folio y origen del pedido segun los campos finales de `PED_CLIENTEENC`.

## Datos comerciales que debe poder resolver

[CONFIRMADO] El motor debe poder consultar o derivar, desde la base comercial, al menos:

- lista de precios;
- portafolio;
- producto;
- unidad;
- multiplo;
- precio vigente;
- descuentos;
- promociones;
- combos;
- impuestos;
- condiciones comerciales necesarias.

[NO CONFIRMADO] No estan cerradas todas las reglas de prioridad, vigencia, acumulacion, exclusion o redondeo de precios, descuentos, promociones, combos e impuestos.

## Procesamiento

[CONFIRMADO] El flujo funcional objetivo es:

```text
cliente/direccion
  -> contexto comercial
  -> productos disponibles
  -> unidades/multiplos
  -> precio
  -> cantidad efectiva
  -> descuentos
  -> promociones
  -> combos
  -> impuestos
  -> validaciones
  -> persistencia
```

[CONFIRMADO] El cliente y direccion se resuelven mediante `CTECLI_CODIGO_K` y `CTEDIR_CODIGO_K`.

[CONFIRMADO] Los productos disponibles deben depender del contexto comercial y de la informacion mantenida por FROID/FROG.

[CONFIRMADO] El calculo debe considerar unidad, multiplo y cantidad efectiva.

[NO CONFIRMADO] Falta documentar con evidencia directa:

- orden exacto de aplicacion de descuentos;
- orden exacto de aplicacion de promociones;
- orden exacto de aplicacion de combos;
- redondeos por linea y por encabezado;
- manejo de impuestos por producto/cliente;
- comportamiento de piezas/fracciones;
- validaciones bloqueantes frente a validaciones informativas.

## Salida

[CONFIRMADO] El motor debe producir informacion equivalente a las estructuras:

- `PED_CLIENTEENC`
- `PED_CLIENTEDET`

[CONFIRMADO] La salida debe dejar el pedido preparado para que FROID/FROG pueda sincronizarlo posteriormente.

[NO CONFIRMADO] Falta confirmar todos los campos requeridos, valores por defecto, estados, banderas, folios, marcas de auditoria y marcas de sincronizacion que FROID/FROG espera en `PED_CLIENTEENC` y `PED_CLIENTEDET`.

## Restricciones de implementacion futura

[CONFIRMADO] No se debe crear un motor independiente que invente catalogos, precios o reglas propias.

[CONFIRMADO] TA debe usar los datos comerciales mantenidos por FROID/FROG.

[CONFIRMADO] La seleccion visual del cliente en TA debe terminar en una identidad comercial compatible, no en una duplicacion del modelo comercial dentro de `atlas.db`.
