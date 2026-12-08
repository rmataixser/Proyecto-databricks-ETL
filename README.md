# Proyecto ETL en Databricks: BiciMAD, tiempo y calidad del aire en Madrid (2022)

Proyecto de la asignatura de ETL del Máster. Juntamos tres fuentes de datos de Madrid en 2022 (viajes de BiciMAD, meteorología horaria y calidad del aire) para estudiar si el tiempo y la contaminación influyen en el uso de la bici pública.

Esta entrega corresponde al **Trabajo 1: ingesta y calidad de datos**. Llega hasta la capa silver; la capa gold y el análisis quedan para el Trabajo 2.

## Preguntas analíticas

1. ¿Influye el tiempo en los viajes en bici?
2. ¿Influye la calidad del aire en los viajes en bici?
3. ¿Influyen los días que se llevan sin llover en el aumento de partículas contaminantes en el aire?
4. ¿Qué estaciones de BiciMAD tienen más uso en los días de peor calidad del aire?
5. ¿Los días sin viento tienen peor calidad del aire?

Las tres fuentes se cruzan por **fecha y hora local de Madrid** (columnas `fecha` y `hora` en las tres tablas silver).

## Equipo y reparto de tareas

| Persona | Trabajo |
|---|---|
| Ricardo | Configuración del proyecto (`00_config`), módulo de la API de Open-Meteo (`src/`), script de descarga local y documentación del error 429, extracción de Open-Meteo a bronze (anidada y aplanada), perfilado de Open-Meteo (`02c`), diagnóstico de duraciones en el perfilado de BiciMAD (`02a`), las tres tablas silver (`03a`, `03b`, `03c`), corrección de la carga de calidad del aire |
| Juan Pablo | Extracción a bronze de calidad del aire (`01b`) y de BiciMAD (`01c`), corrección de la lectura del CSV de BiciMAD (`escape`), perfilado de BiciMAD (`02a`) y de calidad del aire (`02b`) |

El detalle de quién hizo cada cambio está en el historial de commits.

## Fuentes de datos

| Fuente | Qué contiene | Cómo se obtiene | Formato | Volumen | Licencia |
|---|---|---|---|---|---|
| **BiciMAD** | Viajes de la bici pública de Madrid en 2022 | Descarga manual desde [Kaggle](https://www.kaggle.com/datasets/carlosborrajo/madrid-bike-sharing-dataset) y subida al volumen | 1 CSV (~1 GB) | 4 144 134 viajes | Ver la página de Kaggle |
| **Open-Meteo** | Tiempo horario en Madrid (temperatura, lluvia, nieve, nubes, viento...) | API de histórico (`archive-api.open-meteo.com`), un JSON por mes | 12 JSON | 8 760 horas | CC BY 4.0 |
| **Calidad del aire** | Mediciones horarias de contaminantes de las estaciones del Ayuntamiento | Descarga manual desde [datos.madrid.es](https://datos.madrid.es/dataset/201200-0-calidad-aire-horario) y subida al volumen | 12 CSV mensuales (separador `;`) | 47 223 filas (1 133 352 mediciones) | CC BY 4.0 |

**Ojo con calidad del aire:** en el portal, los ficheros no dicen el año en el nombre. El de 2022 es **`201200-23-calidad-aire-horario-zip`**. El de al lado (`201200-22`) es 2005, y se llegó a cargar por error.

**Ojo con Open-Meteo:** desde Databricks Free Edition la API suele devolver error 429 (límite diario agotado por otros usuarios de la misma IP). Por eso hay un fallback: se descargan los JSON en local con `scripts/descarga_openmeteo_local.py`, se guardan en `Entregable_1/muestras/openmeteo/` y el notebook de extracción los usa si la API falla. Está explicado en `Entregable_1/docs/incidencia_openmeteo_429.md`.

## Arquitectura

Seguimos la arquitectura medallion en Unity Catalog, catálogo `workspace`, esquema `proyecto_etl`.

```
raw (volumen /Volumes/workspace/proyecto_etl/raw/)
 ├── accidentes/formato_2015_2018/*.csv      (2015-2018, 4 CSV)
 ├── accidentes/formato_2019_2025/*.csv      (2019-2025, 7 CSV)
 ├── calidad_aire/csv/*.csv                  (2015-2025, 121 CSV)
 └── openmeteo/openmeteo_AAAA-MM.json        (2014-12 a 2025-12, 133 JSON)
        │
        ▼
bronze (datos tal cual llegan, todo texto, con _ingest_ts y _source_file)
 ├── bronze_accidentes_2015_2018
 ├── bronze_accidentes_2019_2025
 ├── bronze_calidad_aire
 ├── bronze_openmeteo              (anidada: una fila por mes)
 └── bronze_openmeteo_aplanada     (una fila por hora, sin tipar)
        │
        ▼
silver (limpias, tipadas, con restricciones y comentarios)
 ├── silver_accidentes              + silver_accidentes_cuarentena
 ├── silver_calidad_aire            + silver_calidad_aire_cuarentena
 ├── silver_calidad_aire_ciudad     (media de Madrid por hora, para los cruces)
 └── silver_openmeteo               (sin cuarentena: ninguna regla descarta filas)
```

## Cómo ejecutarlo

**Requisitos:** un workspace de Databricks Free Edition con este repositorio clonado como carpeta Git y cómputo serverless.

1. **Ejecutar `00_config`.** Crea el esquema `proyecto_etl`, el volumen `raw` y las carpetas de cada fuente. Si ya existen, no borra nada.
2. **Subir los ficheros que no van en Git** (pesan demasiado). Desde *Catalog → workspace → proyecto_etl → Volumes → raw*:
   - BiciMAD: crear la carpeta `bicimad/bicimad_kaggle/` y subir el CSV de Kaggle descomprimido con el nombre `bicimad_trips.csv`.
   - Calidad del aire: crear la carpeta `calidad_aire/calidad_aire_2022_csv/` y subir solo los 12 `.csv` del zip `201200-23` (2022). Sin unirlos, Spark los lee todos juntos.
   - Open-Meteo no hace falta subirlo: lo descarga el propio notebook.
3. **Extracción a bronze:** `extraccion_raw_y_bronze`, `01b` y `01c`. Comprobaciones rápidas: calidad del aire debe dar 47 223 filas y 12 ficheros; BiciMAD, 4 144 134 filas; Open-Meteo aplanada, 8 760 filas.
4. **Perfilado:** `02a`, `02b` y `02c`.
5. **Silver:** `03a`, `03b` y `03c`.

Todos los notebooks se pueden ejecutar varias veces sin duplicar datos (escriben con `overwrite`).

## Resumen de calidad

Cada perfilado termina con un resumen de problemas, y cada silver empieza con su catálogo de reglas (ID, columna, problema, regla, dimensión y acción). En total hay **19 reglas**:

| Fuente | Reglas | Lo más importante |
|---|---|---|
| BiciMAD | BM1–BM10 | 70 326 viajes duplicados eliminados; 139 482 viajes en cuarentena (3,4 %), sobre todo porque `lock_date` no cuadra con la duración; 3 934 326 viajes en silver |
| Calidad del aire | CA1–CA4 | 25 462 mediciones no válidas (N) con el valor a NULL; 1 medición válida negativa (PM2,5, -12) en cuarentena; 1 133 351 mediciones en silver |
| Open-Meteo | OM1–OM5 | Tipado, paso de UTC a hora de Madrid, 84 horas con dirección del viento 360 normalizadas a 0, unidades y nombres en castellano; 8 760 horas en silver |

Las tres silver tienen restricciones Delta (`NOT NULL` y `CHECK`), con una prueba de que un dato inválido se rechaza, y comentarios en tabla y columnas. Las direcciones y coordenadas de BiciMAD están marcadas como PII.

## Incidencias y decisiones

- **Error 429 de Open-Meteo:** se resolvió con la descarga local y el fallback (ver `docs/`).
- **BiciMAD, 3 filas mal leídas:** había comillas dobles dentro de las direcciones. Se arregló leyendo el CSV con `escape`.
- **BiciMAD, `lock_date` con la hora mal:** en 139 004 viajes, `lock_date - unlock_date` no cuadra con `trip_minutes`, y en el 99,99 % la diferencia son horas exactas. Nos fiamos de `trip_minutes` y esos viajes van a cuarentena (diagnóstico en `02a`).
- **Calidad del aire de 2005 por error:** se había subido el zip equivocado. Se cambió por el de 2022 y se volvieron a ejecutar `01b`, `02b` y `03b`.
- **Hora local:** Open-Meteo viene en UTC y se convierte a hora de Madrid. Lo comprobamos con el cambio de hora del 27/03/2022: en BiciMAD no hay ningún viaje entre las 02:00 y las 02:59, y en calidad del aire esa hora no tiene ninguna medición válida. Las tres fuentes quedan en hora local de Madrid.
- **Primera hora del año:** al pasar Open-Meteo a hora de Madrid, el 01/01/2022 a las 00:00 se queda sin datos de tiempo (sería el 31/12/2021 en UTC, que no se descargó).
- **Calidad del aire, hora de cada medición:** la columna `H01` es la media de 00:00 a 01:00, así que en silver se guarda como `hora = 0`, igual que en las otras fuentes.

## Estado del trabajo

| Fase | BiciMAD | Calidad del aire | Open-Meteo |
|---|---|---|---|
| Extracción a bronze | Hecho | Hecho | Hecho (anidada y aplanada) |
| Perfilado | Hecho | Hecho | Hecho |
| Silver + cuarentena | Hecho | Hecho | Hecho (no necesita cuarentena) |
| Métricas de calidad | Pendiente | Pendiente | Pendiente |

**Pendiente:**
- Notebook `04_metricas_calidad`: tabla `calidad_metricas` con valores antes y después (completitud, validez, unicidad e integridad referencial), `assert` automáticos y gráfico. Falta decidir el cruce para la integridad referencial.
- Añadir la celda de tipos (`dtypes`) a los perfilados `02a` y `02b`, que pide el enunciado ("tipos inferidos").
- En `02c`, cambiar "pendiente de comprobar en silver" por "comprobado en 03a y 03b".
- Renombrar `extraccion_raw_y_bronze` a un nombre numerado (por ejemplo, `01a_extraccion_openmeteo`).
- Crear el `.gitignore` (que no se suban CSV, `venv`...).
- Memoria en PDF (máximo 6 páginas) con el informe de calidad y el reparto de tareas.
- Etiqueta `entrega-t1` en el commit final.
