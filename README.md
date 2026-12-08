# Proyecto ETL en Databricks: accidentes de tráfico, tiempo y calidad del aire en Madrid (2015-2025)

Proyecto de la asignatura de ETL del Máster. Juntamos tres fuentes de datos de Madrid entre 2015 y 2025 (accidentes de tráfico, meteorología horaria y calidad del aire) para estudiar si el tiempo y la contaminación se relacionan con la accidentalidad.

Esta entrega corresponde al **Trabajo 1: ingesta y calidad de datos**. Llega hasta la capa silver; la capa gold y el análisis quedan para el Trabajo 2.

## Preguntas analíticas

1. ¿Influye la meteorología en los accidentes?
2. ¿Cuándo hay más accidentes?
3. ¿La contaminación sigue el mismo ritmo que los accidentes?
4. ¿Cómo ha cambiado el distrito Centro con las restricciones al tráfico?
5. ¿Qué se asocia a los accidentes más graves?

Las tres fuentes se cruzan por **fecha y hora local de Madrid** (columnas `fecha` y `hora` en las tablas silver).

## Equipo y reparto de tareas

| Persona | Trabajo |
|---|---|
| Ricardo | Configuración. Módulo de la API de Open-Meteo, script de descarga local y documentación del error 429; extracción de Open-Meteo a bronze y su perfilado; diagnóstico del perfilado de BiciMAD; corrección de la carga de calidad del aire. Tras el cambio de dominio: extracción y perfilado de accidentes, adaptación de Open-Meteo y calidad del aire a 2015-2025, revisión de los perfilados y las tres tablas silver con cuarentena, restricciones y comentarios. |
| Juan Pablo | Extracción a bronze de calidad del aire y de BiciMAD; corrección de la lectura del CSV de BiciMAD; perfilado de BiciMAD y de calidad del aire. Tras el cambio de dominio: revisión de las tablas silver; notebook de métricas de calidad (tabla `calidad_metricas`, métricas por dimensión enlazadas a los problemas del perfilado, comprobaciones automáticas y gráfico antes/después); actualización del README; memoria. |

## Fuentes de datos

| Fuente | Qué contiene | Cómo se obtiene | Formato | Volumen | Licencia |
|---|---|---|---|---|---|
| **Accidentes de tráfico** | Personas implicadas en accidentes registrados por la Policía Municipal | Descarga manual desde [datos.madrid.es](https://datos.madrid.es) («Accidentes de tráfico de la ciudad de Madrid») y subida al volumen | 11 CSV anuales (`;`), con dos estructuras: 2015-2018 (26 columnas, Latin-1) y 2019-2025 (19 columnas, UTF-8) | 439 607 filas | Condiciones de uso de datos.madrid.es (citar la fuente) |
| **Open-Meteo** | Tiempo horario en Madrid (temperatura, lluvia, nieve, nubes, viento...) | API de histórico (`archive-api.open-meteo.com`), un JSON por mes | 133 JSON (diciembre de 2014 a diciembre de 2025) | 97 176 horas | CC BY 4.0 |
| **Calidad del aire** | Mediciones horarias de contaminantes de las estaciones del Ayuntamiento | Descarga manual desde [datos.madrid.es](https://datos.madrid.es/dataset/201200-0-calidad-aire-horario) y subida al volumen | 120 CSV mensuales (2015-2024) + 1 CSV anual (`2025-aire.csv`), separador `;` | 603 820 filas (14 491 680 mediciones) | Condiciones de uso de datos.madrid.es (citar la fuente) |

**Ojo con calidad del aire:** el fichero de 2025 es anual, trae BOM, comillas y saltos de línea de Windows, e incluye 38 194 filas provisionales de 2026 (se filtran en silver). Se sube tal cual, junto a los mensuales.

**Ojo con Open-Meteo:** desde Databricks Free Edition la API suele devolver error 429 (límite diario agotado por otros usuarios de la misma IP). Por eso hay un fallback: se descargan los JSON en local con `scripts/descarga_openmeteo_local.py`, se guardan en `Entregable_1/muestras/openmeteo/` y el notebook de extracción los usa si la API falla. Está explicado en `Entregable_1/docs/incidencia_openmeteo_429.md`.

## Arquitectura

Lakehouse con dos capas, bronze y silver, en Unity Catalog (catálogo `workspace`, esquema `proyecto_etl`).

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

calidad_metricas                    (métricas de calidad antes y después)
```

## Cómo ejecutarlo

**Requisitos:** un workspace de Databricks Free Edition con este repositorio clonado como carpeta Git y cómputo serverless.

1. **Ejecutar `00_config`.** Crea el esquema `proyecto_etl`, el volumen `raw` y las carpetas de cada fuente. Si ya existen, no borra nada.
2. **Subir los ficheros que no van en Git** (pesan demasiado). Desde *Catalog → workspace → proyecto_etl → Volumes → raw*, subir los `.csv` sueltos (sin carpetas dentro):
   - Accidentes: `2015.csv` a `2018.csv` en `accidentes/formato_2015_2018/` y `2019.csv` a `2025.csv` en `accidentes/formato_2019_2025/`.
   - Calidad del aire: los 120 CSV mensuales y `2025-aire.csv` en `calidad_aire/csv/`.
   - Open-Meteo no hace falta subirlo: lo descarga el propio notebook.
3. **Extracción a bronze:** `01a`, `01b` y `01c`. Comprobaciones rápidas: Open-Meteo aplanada, 97 176 filas; calidad del aire, 603 820 filas y 121 ficheros; accidentes, 117 290 + 322 317 filas.
4. **Perfilado:** `02a`, `02b` y `02c`.
5. **Silver:** `03a`, `03b` y `03c`. Comprobaciones rápidas: `silver_accidentes`, 425 029 filas (+ 14 578 en cuarentena); `silver_calidad_aire`, 13 574 950 mediciones (+ 74 en cuarentena); `silver_calidad_aire_ciudad` y `silver_openmeteo`, 96 432 horas cada una.
6. **Métricas de calidad:** `04_MetricasDeCalidad`. Debe terminar con «Todas las métricas críticas cumplen».

Todos los notebooks se pueden ejecutar varias veces sin duplicar datos (escriben con `overwrite`). Conviene usar siempre *Run all*: si el cómputo se desconecta, las variables de `00_config` se pierden.

## Resumen de calidad

Cada perfilado termina con un resumen de problemas, y cada silver empieza con su catálogo de reglas (ID, columna, problema, regla, dimensión y acción). En total hay **34 problemas**, cada uno con su regla: 22 se corrigen, 3 van a cuarentena, 2 se filtran por estar fuera del periodo, 1 se marca y 6 se documentan como limitaciones de la fuente.

| Fuente | Reglas | Lo más importante |
|---|---|---|
| Accidentes | AC1–AC17 | Unión de los dos formatos con un diccionario de equivalencias; vocabularios unificados (CONDUCTOR / Conductor...); hora de inicio 0-23 en los dos formatos; código de distrito deducido en 2015-2018; 14 578 testigos en cuarentena; 15 752 filas repetidas marcadas con `es_repetida` (no se borran); 425 029 filas en silver |
| Calidad del aire | CA1–CA10 | Paso de 24 columnas por día a una fila por hora; 204 138 mediciones no válidas con el valor a NULL; 74 mediciones válidas negativas en cuarentena; 916 656 mediciones de 2026 filtradas; 13 574 950 mediciones en silver |
| Open-Meteo | OM1–OM7 | Tipado, paso de UTC a hora de Madrid, 1 141 horas con dirección del viento 360 normalizadas a 0, 744 horas de diciembre de 2014 filtradas, unidades y nombres en castellano; 96 432 horas en silver |

Las tres silver tienen restricciones Delta (`NOT NULL` y `CHECK`), con una prueba de que un dato inválido se rechaza, y comentarios en tabla y columnas. Las columnas personales de accidentes (sexo, edad, lesividad, positivos en alcohol y drogas) están marcadas como PII.

**Métricas de calidad (`04_MetricasDeCalidad`):** la tabla `calidad_metricas` guarda 34 métricas antes (bronze) y después (silver), ordenadas por las dimensiones de la Sesión 4 (exactitud, completitud, consistencia, validez, unicidad y actualidad) más la integridad referencial. Cada métrica indica el problema del perfilado que comprueba. Hay 32 `assert` (uno por métrica crítica, con su umbral), uno más que falla si alguna métrica empeora respecto a bronze, y un gráfico antes y después.

## Incidencias y decisiones

- **Cambio de dominio:** el proyecto empezó con BiciMAD en 2022 y se cambió a accidentes de tráfico 2015-2025. Se eliminaron los notebooks de BiciMAD y se adaptaron los de Open-Meteo y calidad del aire al nuevo periodo.
- **Error 429 de Open-Meteo:** se resolvió con la descarga local y el fallback (ver `docs/`).
- **Dos formatos de accidentes:** se guardan en dos tablas bronze y se unen en silver con un diccionario explícito de equivalencias, para que cada emparejamiento quede a la vista.
- **Hora local:** Open-Meteo viene en UTC y se convierte a hora de Madrid; accidentes y calidad del aire ya vienen en hora local. Lo comprobamos con los cambios de hora de marzo: no hay ningún accidente ni medición válida a las 2:00.
- **Primera hora del periodo:** Open-Meteo se descarga desde diciembre de 2014 para tener las 00:00 del 01/01/2015 en hora de Madrid.
- **Cambio de hora de octubre:** en hora local la hora 2 se repite, así que la clave (fecha, hora) de `silver_openmeteo` no es única en esas 11 horas. Hay que tratarlo antes de construir la tabla de hechos del Trabajo 2.
- **Calidad del aire, hora de cada medición:** la columna `H01` es la media de 00:00 a 01:00, así que en silver se guarda como `hora = 0`, igual que en las otras fuentes.
- **Calidad del aire de 2025:** las comprobaciones automáticas detectaron una ejecución sin el fichero de 2025 (cobertura del 91 % de los días). Se resolvió subiéndolo.

## Estado del trabajo

| Fase | Accidentes | Calidad del aire | Open-Meteo |
|---|---|---|---|
| Extracción a bronze | Hecho | Hecho | Hecho (anidada y aplanada) |
| Perfilado | Hecho | Hecho | Hecho |
| Silver + cuarentena | Hecho | Hecho | Hecho (no necesita cuarentena) |
| Métricas de calidad | Hecho | Hecho | Hecho |

**Pendiente:**
- Etiqueta `entrega-t1` en el commit final.
