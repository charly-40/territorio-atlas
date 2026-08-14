# Objetivo del motor de pedidos

## Objetivo funcional

[CONFIRMADO] Territorio Atlas debera incorporar posteriormente un motor de captura de pedidos compatible con el comportamiento comercial de FROID/FROG.

[CONFIRMADO] El objetivo no es reemplazar a FROID/FROG como propietario de la informacion comercial, sino permitir que TA capture un pedido usando el cliente seleccionado en su propia UI y produzca resultados estructurales equivalentes para que FROID/FROG pueda sincronizarlos posteriormente con CRS.

## Responsabilidades de FROID/FROG

[CONFIRMADO] FROID/FROG sigue siendo responsable de:

- descargar las bases de datos comerciales;
- mantener actualizados los catalogos;
- mantener precios, listas, portafolios, promociones, combos, descuentos e impuestos;
- realizar la sincronizacion con CRS;
- enviar posteriormente los pedidos.

## Responsabilidades de Territorio Atlas

[CONFIRMADO] Territorio Atlas sera responsable de:

- seleccionar el cliente mediante su propia UI;
- seleccionar el cliente desde el mapa o widget de informacion del cliente;
- obtener la identidad FROID/FROG del cliente;
- utilizar los datos comerciales descargados por FROID/FROG;
- reproducir las reglas de calculo necesarias para crear el pedido;
- generar en la base comercial los mismos resultados estructurales que FROID;
- dejar el pedido preparado para que FROID pueda sincronizarlo posteriormente.

## Relacion entre atlas.db y la base comercial

[CONFIRMADO] `atlas.db` es la base propia de Territorio Atlas y contiene el modelo enriquecido de TA.

[CONFIRMADO] `atlas.db` no debe convertirse en una copia de la base comercial de FROID/FROG.

[CONFIRMADO] La informacion comercial pertenece a la base que FROID/FROG descarga y mantiene.

[NO CONFIRMADO] La ubicacion exacta, nombre final, modo de acceso y ciclo de vida de la base comercial dentro del dispositivo deben verificarse antes de implementar el motor.

## Identidad compartida del cliente

[CONFIRMADO] La identidad comercial confirmada para relacionar un cliente de TA con el cliente comercial de FROID/FROG es:

- `CTECLI_CODIGO_K`
- `CTEDIR_CODIGO_K`

[CONFIRMADO] La seleccion visual del cliente en TA es independiente del motor comercial.

[CONFIRMADO] El resultado de cualquier seleccion de cliente en TA debe terminar proporcionando `CTECLI_CODIGO_K` y `CTEDIR_CODIGO_K` para cargar el contexto comercial.

## Compatibilidad del pedido

[CONFIRMADO] La arquitectura conceptual objetivo es:

```text
FROID/FROG
  -> descarga y mantiene BD comercial
  -> BD comercial
  -> Territorio Atlas
  -> seleccion cliente
  -> cliente + direccion/sucursal FROID
  -> contexto comercial
  -> motor de pedido
  -> PED_CLIENTEENC / PED_CLIENTEDET
  -> FROID/FROG
  -> sincronizacion CRS
```

[NO CONFIRMADO] Todavia no esta documentado aqui el conjunto completo de campos obligatorios, estados, banderas y marcas de sincronizacion que FROID/FROG requiere para aceptar y enviar un pedido.
