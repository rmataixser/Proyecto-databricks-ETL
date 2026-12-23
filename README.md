# Proyecto ETL en Databricks: accidentes de tráfico, tiempo y calidad del aire en Madrid (2015-2025)

Proyecto de la asignatura de ETL del Máster (CUNEF Universidad, 2026-27), Grupo 12. Juntamos tres fuentes de datos de Madrid entre 2015 y 2025 (accidentes de tráfico, meteorología horaria y calidad del aire) para estudiar cuándo, dónde y en qué condiciones hay más accidentes y más graves.

| Entrega | Qué cubre | Etiqueta |
|---|---|---|
| **Trabajo 1** · Ingesta y calidad de datos | Raw, bronze, perfilado, silver y métricas de calidad | `entrega-t1` |
| **Trabajo 2** · Modelo dimensional y arquitectura lakehouse | Capa gold (modelo en estrella con SCD2), carga incremental, comprobaciones de calidad, Job de Databricks y preguntas de negocio en SQL | `entrega-t2` |

Las memorias en PDF están en `Entregable_1/docs/`.

## Preguntas de negocio

1. ¿Influye la meteorología en los accidentes?
2. ¿Cuándo hay más accidentes?
3. ¿La contaminación sigue el mismo ritmo que los accidentes?
4. ¿Cómo ha cambiado el distrito Centro con las restricciones al tráfico?
5. ¿Qué se asocia a los accidentes más graves?

Se responden con SQL sobre la capa gold en `08_preguntas_negocio` (las mismas consultas están en `Entregable_1/sql/`, una por pregunta). Las tres fuentes se cruzan por **fecha y hora local de Madrid**.

## Equipo y reparto de tareas

**Trabajo 2** (50 % cada uno):

| Persona | Trabajo |
|---|---|
| Ricardo Mataix | Diseño del modelo dimensional (`docs/diseno_gold.md`); dimensiones, incluida la SCD2 de distritos y el calendario laboral (`05`); tablas de hechos con carga incremental y prueba de idempotencia (`06`); claves subrogadas (`src/gold_claves.py`); diagrama de arquitectura; memoria. |
| Juan Pablo Dávila | Comprobaciones de calidad de gold (`07`); Job de Databricks (configuración, ejecución y exportación a `jobs/`); consultas SQL de las cinco preguntas y vista mensual (`08` y `sql/`); presentación. |

**Trabajo 1:**

| Persona | Trabajo |
|---|---|
| Ricardo Mataix | Configuración; módulo de la API de Open-Meteo, descarga local y documentación del error 429; extracción y perfilado de Open-Meteo y de accidentes; adaptación de Open-Meteo y calidad del aire a 2015-2025; las tres tablas silver con cuarentena, restricciones y comentarios. |
| Juan Pablo Dávila | Extracción y perfilado de calidad del aire; revisión de las tablas silver; notebook de métricas de calidad (`calidad_metricas`); README; memoria. |

## Fuentes de datos

| Fuente | Qué contiene | Cómo se obtiene | Formato | Volumen | Licencia |
|---|---|---|---|---|---|
| **Accidentes de tráfico** | Personas implicadas en accidentes registrados por la Policía Municipal | Descarga manual desde [datos.madrid.es](https://datos.madrid.es) y subida al volumen | 11 CSV anuales (`;`) con dos estructuras: 2015-2018 (26 columnas, Latin-1) y 2019-2025 (19 columnas, UTF-8) | 439 607 filas | Condiciones de uso de datos.madrid.es (citar la fuente) |
| **Open-Meteo** | Tiempo horario en Madrid (temperatura, lluvia, nieve, nubes, viento...) | API de histórico (`archive-api.open-meteo.com`), un JSON por mes, con copia de respaldo en el repositorio | 133 JSON (diciembre de 2014 a diciembre de 2025) | 97 176 horas | CC BY 4.0 |
| **Calidad del aire** | Mediciones horarias de contaminantes de las estaciones del Ayuntamiento | Descarga manual desde [datos.madrid.es](https://datos.madrid.es/dataset/201200-0-calidad-aire-horario) y subida al volumen | 120 CSV mensuales (2015-2024) + 1 CSV anual (`2025-aire.csv`), separador `;` | 603 820 filas (14 491 680 mediciones) | Condiciones de uso de datos.madrid.es (citar la fuente) |
| **Calendario laboral** (referencia) | Festivos nacionales, de la Comunidad de Madrid y locales | [datos.madrid.es](https://datos.madrid.es), conjunto «Calendario laboral»; guardado en el repositorio | CSV (`;`) | 5 477 días (2013-2027) | Condiciones de uso de datos.madrid.es |
| **Cambios de régimen de tráfico** (referencia, elaboración propia) | Fechas de Madrid Central y de las ZBEDEP de Distrito Centro y Plaza Elíptica | Normativa municipal (BOCM y Ayuntamiento); guardado en el repositorio | CSV de 4 filas, con la fuente de cada fecha | 4 cambios | — |

**Datos de referencia en Git:** el calendario laboral y los cambios de régimen están en `Entregable_1/datos_referencia/`. Son pequeños, forman parte de la lógica del modelo y así cualquiera que clone el repositorio los tiene sin subir nada a mano.

**Open-Meteo:** desde Databricks Free Edition la API suele devolver error 429 (límite diario agotado por otros usuarios de la misma IP). Por eso hay un fallback: los JSON se descargan en local con `scripts/descarga_openmeteo_local.py`, se guardan en `Entregable_1/muestras/openmeteo/` (los 133 meses del periodo) y el notebook de extracción los usa si la API falla. Está explicado en `Entregable_1/docs/incidencia_openmeteo_429.md`.

**Calidad del aire:** el fichero de 2025 es anual, trae BOM, comillas y saltos de línea de Windows, e incluye 38 194 filas provisionales de 2026, que se filtran en silver. Se sube tal cual, junto a los mensuales.

## Arquitectura

Lakehouse medallion en Unity Catalog (catálogo `workspace`, esquema `proyecto_etl`). Diagrama completo en la memoria del Trabajo 2.

```
raw (volumen /Volumes/workspace/proyecto_etl/raw/)
 ├── accidentes/formato_2015_2018/*.csv  ·  accidentes/formato_2019_2025/*.csv
 ├── calidad_aire/csv/*.csv
 └── openmeteo/openmeteo_AAAA-MM.json
        │  01 extracción
        ▼
bronze (tal cual llegan, todo texto, con _ingest_ts y _source_file)
 ├── bronze_accidentes_2015_2018 · bronze_accidentes_2019_2025
 ├── bronze_calidad_aire
 └── bronze_openmeteo (anidada) · bronze_openmeteo_aplanada
        │  03 limpieza (02 perfilado y 04 métricas de calidad)
        ▼
silver (limpias, tipadas, con restricciones, comentarios y cuarentena)
 ├── silver_accidentes            + silver_accidentes_cuarentena
 ├── silver_calidad_aire          + silver_calidad_aire_cuarentena
 ├── silver_calidad_aire_ciudad   (media de Madrid por hora)
 └── silver_openmeteo
        │  05 dimensiones · 06 hechos (MERGE)       datos_referencia/ (Git)
        ▼
gold (modelo en estrella)
 ├── dim_fecha · dim_hora                     (generadas, conformadas)
 ├── dim_distrito                             (SCD2: régimen de tráfico)
 ├── dim_perfil_persona · dim_condiciones     (junk, SCD1)
 ├── dim_vehiculo · dim_tipo_accidente · dim_lesividad · dim_tiempo_atmosferico
 ├── fact_accidente_persona                   (una fila por persona implicada, 425 029)
 ├── fact_ambiente_hora                       (una fila por hora local, 96 432)
 └── gold_calidad_resultados                  (07 comprobaciones de calidad)
        │  08 preguntas de negocio
        ▼
consumo: 5 consultas SQL (sql/) y vista vw_accidentes_mensual
```

## Capa gold (Trabajo 2)

El diseño completo (grano, columnas, claves, matriz bus y estrategia de carga) está en `Entregable_1/docs/diseno_gold.md`.

- **Dos procesos de negocio:** accidentes, con una fila por persona implicada (`fact_accidente_persona`), y condiciones ambientales, con una fila por hora local (`fact_ambiente_hora`: tiempo de Open-Meteo y media de contaminación de la ciudad). Comparten `dim_fecha` y `dim_hora`.
- **SCD2:** `dim_distrito` guarda el historial del régimen de restricción al tráfico (Madrid Central desde el 30/11/2018, ZBEDEP Distrito Centro desde el 22/09/2021, ZBEDEP Plaza Elíptica desde el 22/12/2021). Cada accidente se enlaza con la versión vigente el día del accidente. El nombre del distrito y el resto de dimensiones son SCD1.
- **Claves:** subrogadas con xxhash64 sobre la clave de negocio (`src/gold_claves.py`), deterministas en cada recarga, y miembro desconocido `-1` en todas las dimensiones.
- **Carga incremental e idempotente:** los hechos se cargan con `MERGE` por la clave del grano para un rango de fechas. Con el parámetro `demo_idempotencia = si`, el notebook `06` carga 2015-2024, después 2025 y después 2025 otra vez; la tercera carga inserta 0 filas y actualiza 0.
- **Datos personales:** en gold no entran la calle, el número, las coordenadas ni el minuto (minimización), y la edad solo va por tramos (generalización).
- **Rendimiento:** sin particiones (tablas pequeñas); liquid clustering por fecha y distrito en `fact_accidente_persona`.

## Cómo ejecutarlo

**Requisitos:** un workspace de Databricks Free Edition con este repositorio clonado como carpeta Git y cómputo serverless.

1. **`00_config`.** Crea el esquema `proyecto_etl`, el volumen `raw` y las carpetas de cada fuente. Si ya existen, no borra nada.
2. **Subir los ficheros que no van en Git** (pesan demasiado). Desde *Catalog → workspace → proyecto_etl → Volumes → raw*, subir los `.csv` sueltos:
   - Accidentes: `2015.csv` a `2018.csv` en `accidentes/formato_2015_2018/` y `2019.csv` a `2025.csv` en `accidentes/formato_2019_2025/`.
   - Calidad del aire: los 120 CSV mensuales y `2025-aire.csv` en `calidad_aire/csv/`.
   - Open-Meteo no hace falta subirlo: lo descarga el notebook o lo toma del respaldo.
3. **Extracción a bronze:** `01a`, `01b` y `01c`. Comprobación: Open-Meteo aplanada, 97 176 filas; calidad del aire, 603 820 filas; accidentes, 117 290 + 322 317 filas.
4. **Perfilado:** `02a`, `02b` y `02c` (opcional para llegar a gold).
5. **Silver:** `03a`, `03b` y `03c`. Comprobación: `silver_accidentes`, 425 029 filas; `silver_calidad_aire_ciudad` y `silver_openmeteo`, 96 432 horas.
6. **Métricas de calidad del Trabajo 1:** `04_MetricasDeCalidad`.
7. **Gold:** `05_gold_dimensiones` y después `06_gold_hechos`. Comprobación: 425 029 personas y 96 432 horas; `dim_distrito` con 25 versiones de 21 distritos.
8. **Calidad de gold:** `07_gold_calidad`. Si alguna comprobación falla, el notebook se detiene.
9. **Preguntas de negocio:** `08_preguntas_negocio`.

**Con el Job:** los pasos 5 a 9 se ejecutan de una vez con el Job `proyecto_etl_pipeline`. Su definición está en `Entregable_1/jobs/proyecto_etl_pipeline.yml`:
- **Tareas:** 7. Las tres silver en paralelo, después dimensiones → hechos → calidad → preguntas.
- **Parámetros:** `catalogo`, `esquema`, `fecha_desde` y `fecha_hasta`. Con un rango de fechas más corto se carga solo ese periodo, si falta cuota en Free Edition.
- **Cómputo:** serverless.
- **Evidencia:** la ejecución correcta (10 min 52 s) está en `Entregable_1/docs/` (`Evidencia Jobs1.png` y `Evidencia Jobs2.png`).

Todos los notebooks se pueden ejecutar varias veces sin duplicar datos: bronze y silver escriben con `overwrite`, y gold con `MERGE`. Conviene usar siempre *Run all*, porque si el cómputo se desconecta se pierden las variables de `00_config`.

## Resumen de calidad

- **Trabajo 1:** 34 problemas detectados en el perfilado, cada uno con su regla en silver (22 se corrigen, 3 van a cuarentena, 2 se filtran por estar fuera del periodo, 1 se marca y 6 se documentan como limitaciones de la fuente). La tabla `calidad_metricas` guarda 34 métricas antes y después. Las silver tienen restricciones Delta y las columnas personales de accidentes están marcadas como PII.
- **Trabajo 2:** `07_gold_calidad` comprueba la unicidad del grano, que no haya claves vacías ni huérfanas, sumas de control frente a silver, la coherencia del historial de distritos, rangos válidos, actualidad y volumen por año. Guarda cada ejecución en `gold_calidad_resultados`.

## Incidencias y decisiones

- **Cambio de dominio:** el proyecto empezó con BiciMAD en 2022 y se cambió a accidentes de tráfico 2015-2025.
- **Error 429 de Open-Meteo:** resuelto con la descarga local y el fallback (ver `docs/`).
- **Dos formatos de accidentes:** dos tablas bronze unidas en silver con un diccionario explícito de equivalencias.
- **Hora local:** Open-Meteo viene en UTC y se convierte a hora de Madrid. Lo comprobamos con los cambios de hora de marzo: no hay ningún accidente ni medición válida a las 2:00.
- **Cambio de hora de octubre:** en hora local, la hora 2 se repite en `silver_openmeteo`. En `fact_ambiente_hora` las dos horas se juntan en una fila (precipitación sumada, resto promediado).
- **Calidad del aire a nivel de ciudad en gold:** se usa la media de Madrid por hora (96 432 filas en lugar de 13,6 millones), por coste en Free Edition y porque el tiempo de Open-Meteo también es un único punto. La tabla por estación sigue en silver.
- **Cambio de formato de accidentes en 2019:** hasta 2018 solo se registraban accidentes con heridos o daños municipales, así que las comparaciones entre periodos se hacen con porcentajes y con cautela.

## Estructura del repositorio

```
Entregable_1/
├── notebooks/         00 a 08 (ejecutados, con salidas)
├── sql/               consultas de las 5 preguntas y vista mensual
├── jobs/              definición del Job exportada (YAML)
├── src/               cliente de Open-Meteo y claves subrogadas de gold
├── scripts/           descarga local de Open-Meteo
├── datos_referencia/  calendario laboral y cambios de régimen de tráfico
├── muestras/          respaldo de los JSON de Open-Meteo
└── docs/              memorias, diseño de gold, incidencias y evidencias
```
