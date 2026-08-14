# Ingenieria de pedidos Territorio Atlas / FROID

Esta carpeta conserva el contexto tecnico para una fase futura de Territorio Atlas: incorporar un motor de captura de pedidos compatible con el comportamiento comercial de FROID/FROG.

La fuente de evidencia para reglas comerciales, tablas, campos y persistencia es el proyecto separado donde se investiga FROID/FROG: APK decompilado, fuentes Java decompiladas, resources, `strings.xml`, bases SQLite historicas y notas de ingenieria inversa.

El proyecto decompilado no forma parte fisica de Territorio Atlas. No se deben copiar fuentes Java decompiladas, bases comerciales ni recursos de FROID/FROG dentro de este repositorio salvo que exista una decision explicita posterior.

Esta documentacion no es una implementacion. Su funcion es dejar un contrato inicial, trazable y conservador para que el motor de pedidos de TA se disene posteriormente sin inventar reglas comerciales.

## Documentos

- `OBJETIVO.md`: objetivo funcional y limites entre TA, `atlas.db` y FROID/FROG.
- `CONTRATO_MOTOR_PEDIDOS.md`: contrato inicial del motor y salidas esperadas.
- `MAPA_DATOS_FROID.md`: mapa inicial de tablas y relaciones comerciales.
- `PENDIENTES.md`: incognitas que no deben convertirse en codigo sin evidencia.
- `ARQUITECTURA_MOTOR_PEDIDOS_TA.md`: arquitectura propuesta por modulos para el futuro motor de pedidos.

## Criterios de evidencia

- [CONFIRMADO]: existe evidencia directa en codigo, SQL, base de datos o investigacion documentada.
- [DERIVADO]: conclusion de arquitectura o diseno que se desprende de evidencia confirmada, sin agregar una regla comercial nueva.
- [PROBABLE]: la evidencia apunta claramente a la conclusion, pero falta confirmacion directa.
- [NO CONFIRMADO]: no hay evidencia suficiente para implementarlo como regla.

## Regla operativa

Ninguna regla comercial debe implementarse en Territorio Atlas solamente porque parezca logica. Toda regla futura debe poder rastrearse a evidencia de FROID/FROG, evidencia de la base comercial o una decision explicita de diseno aprobada.
