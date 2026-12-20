# Diseño de la capa gold (Trabajo 2)

Documento de referencia para construir y consultar la capa gold. Fija los nombres de tablas y columnas para que cada parte se pueda programar por separado.

- **Catálogo y esquema:** los mismos del Trabajo 1 (`workspace.proyecto_etl`), con prefijos `dim_`, `fact_` y `vw_`.
- **Notebooks de gold:**
  - `05_gold_dimensiones` y `06_gold_hechos` (Ricardo).
  - `07_gold_calidad`, `08_preguntas_negocio` y el Job (Juan Pablo).
- **Claves subrogadas:** `xxhash64` sobre la clave de negocio (y `valido_desde` en la SCD2). Son deterministas: la misma fila tiene siempre la misma clave en cada recarga.
- **Miembro desconocido:** todas las dimensiones tienen una fila con clave `-1` y texto `Desconocido`. Ninguna clave de los hechos queda a NULL.

## 1. Procesos y grano

| Hecho | Proceso de negocio | Grano | Filas aprox. | Clave del grano |
|---|---|---|---|---|
| `fact_accidente_persona` | Accidentes de tráfico registrados por la Policía Municipal | Una fila por persona implicada en un accidente | 425 000 | `id_persona` |
| `fact_ambiente_hora` | Condiciones ambientales de la ciudad | Una fila por hora local de Madrid | 96 432 | `fecha_key`, `hora_key` |

## 2. Matriz bus

| Proceso | fecha | hora | distrito | perfil_persona | vehiculo | tipo_accidente | lesividad | condiciones | tiempo_atmosferico | estacion |
|---|---|---|---|---|---|---|---|---|---|---|
| Accidentes (personas implicadas) | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | | |
| Ambiente horario (tiempo + aire) | ✓ | ✓ | | | | | | | ✓ | |
| Mediciones por estación (futuro, no implementado) | ✓ | ✓ | ✓ | | | | | | | ✓ |

`dim_fecha` y `dim_hora` son **dimensiones conformadas**: las comparten los dos hechos.

## 3. Dimensiones

### dim_fecha (generada, no extraída)
Una fila por día de 2015-01-01 a 2025-12-31, más la fila `-1`.

| Columna | Tipo | Descripción |
|---|---|---|
| `fecha_key` | int | AAAAMMDD (p. ej. 20230314). `-1` = desconocida |
| `fecha` | date | |
| `anio`, `trimestre`, `mes`, `dia` | int | |
| `nombre_mes` | string | enero … diciembre |
| `anio_mes` | string | 2023-03 |
| `dia_semana_num` | int | 1 = lunes … 7 = domingo |
| `dia_semana` | string | lunes … domingo |
| `es_fin_de_semana` | boolean | sábado o domingo |
| `es_festivo` | boolean | festivo nacional, autonómico o local de Madrid (calendario laboral oficial del Ayuntamiento) |
| `tipo_festivo` | string | Nacional, Comunidad de Madrid o Local; NULL si no es festivo |
| `nombre_festivo` | string | |
| `es_laborable` | boolean | ni fin de semana ni festivo |
| `estacion_anio` | string | invierno, primavera, verano, otoño (estaciones meteorológicas: dic-feb, mar-may, jun-ago, sep-nov) |
| `periodo_covid` | string | Antes, Estado de alarma (14/03/2020-21/06/2020), Después |

### dim_hora (generada)
24 filas más la `-1`.

| Columna | Tipo | Descripción |
|---|---|---|
| `hora_key` | int | 0-23. `-1` = desconocida |
| `hora` | int | |
| `tramo` | string | "08:00-08:59" |
| `franja` | string | Madrugada (0-5), Mañana (6-11), Tarde (12-19), Noche (20-23) |
| `es_hora_punta` | boolean | 7-9 h y 18-20 h |

### dim_distrito (SCD2)

| Columna | Tipo | SCD | Descripción |
|---|---|---|---|
| `distrito_sk` | bigint | | `xxhash64(cod_distrito, valido_desde)`; `-1` = desconocido |
| `cod_distrito` | int | clave de negocio | 1-21 |
| `distrito` | string | SCD1 | nombre oficial |
| `almendra_central` | boolean | SCD1 | uno de los 7 distritos centrales (dentro de la M-30) |
| `regimen_trafico` | string | **SCD2** | Sin restricción, Madrid Central, ZBEDEP Distrito Centro, ZBEDEP parcial (Plaza Elíptica) |
| `fuente_cambio` | string | SCD2 | de dónde sale la fecha del cambio |
| `valido_desde` | date | | |
| `valido_hasta` | date | | 9999-12-31 si está vigente |
| `es_actual` | boolean | | |

**Carga:** situación inicial (todos los distritos "Sin restricción" desde 2015-01-01) y después el **lote de cambios** `datos_referencia/cambios_regimen_distrito.csv`, con fechas reales:
- Centro: Madrid Central, 30/11/2018.
- Centro: ZBEDEP Distrito Centro, 22/09/2021.
- Carabanchel y Usera: ZBEDEP parcial Plaza Elíptica, 22/12/2021.

**Enlace con el hecho:** `cod_distrito` igual y `fecha BETWEEN valido_desde AND valido_hasta`.

### dim_perfil_persona (junk)

| Columna | Tipo | Descripción |
|---|---|---|
| `perfil_sk` | bigint | `xxhash64(tipo_persona, sexo, rango_edad)` |
| `tipo_persona` | string | Conductor, Pasajero, Peatón |
| `sexo` | string | Hombre, Mujer, Desconocido |
| `rango_edad` | string | tramo de edad |
| `edad_min`, `edad_max` | int | límites del tramo |

### dim_vehiculo

| Columna | Tipo | Descripción |
|---|---|---|
| `vehiculo_sk` | bigint | `xxhash64(tipo_vehiculo)` |
| `tipo_vehiculo` | string | detalle de cada formato |
| `categoria_vehiculo` | string | Turismo, Motocicleta, Ciclomotor, Bicicleta y VMP, Furgoneta, Camión, Autobús, Otros |

### dim_tipo_accidente

| Columna | Tipo | Descripción |
|---|---|---|
| `tipo_accidente_sk` | bigint | `xxhash64(tipo_accidente)` |
| `tipo_accidente` | string | detalle de cada formato |
| `grupo_accidente` | string | Colisión, Atropello, Caída, Choque contra obstáculo fijo, Vuelco, Otro |

### dim_lesividad

| Columna | Tipo | Descripción |
|---|---|---|
| `lesividad_sk` | bigint | `xxhash64(cod_lesividad)` |
| `cod_lesividad` | string | letras (2015-2018) o números (2019-2025) |
| `lesividad` | string | descripción (solo 2019-2025) |
| `gravedad` | string | Ileso, Leve, Grave, Fallecido |
| `orden_gravedad` | int | 0 Ileso … 3 Fallecido (para ordenar) |

### dim_condiciones (junk)

| Columna | Tipo | Descripción |
|---|---|---|
| `condiciones_sk` | bigint | `xxhash64(estado_meteorologico, estado_calzada)` |
| `estado_meteorologico` | string | lo que anota la policía en el parte |
| `grupo_meteorologico` | string | Sin precipitación, Lluvia, Nieve, Granizo, Niebla, Hielo, Desconocido |
| `estado_calzada` | string | solo 2015-2018; Desconocido en el resto |

### dim_tiempo_atmosferico

| Columna | Tipo | Descripción |
|---|---|---|
| `tiempo_sk` | bigint | `xxhash64(codigo_wmo)` |
| `codigo_wmo` | int | código del tiempo de Open-Meteo |
| `descripcion` | string | Despejado, Llovizna ligera… |
| `grupo_tiempo` | string | Despejado, Nubes, Niebla, Llovizna, Lluvia, Nieve, Chubascos, Tormenta |
| `hay_precipitacion` | boolean | |

## 4. Hechos

### fact_accidente_persona

| Columna | Tipo | Descripción |
|---|---|---|
| `id_persona` | string | clave del grano (= silver) |
| `num_expediente` | string | dimensión degenerada; sirve para contar accidentes |
| `fecha_key`, `hora_key` | int | FK |
| `distrito_sk`, `perfil_sk`, `vehiculo_sk`, `tipo_accidente_sk`, `lesividad_sk`, `condiciones_sk` | bigint | FK (`-1` si no hay dato) |
| `n_personas` | int | 1. Aditiva |
| `es_herido` | int | 1 si leve o grave. Aditiva |
| `es_grave` | int | 1 si grave. Aditiva |
| `es_fallecido` | int | 1 si fallecido. Aditiva |
| `es_grave_o_fallecido` | int | Aditiva |
| `positivo_alcohol` | int | 1/0; NULL si no consta (2015-2018). Aditiva |
| `positivo_droga` | int | 1 si consta positivo; NULL si no consta. Aditiva |
| `es_repetida` | boolean | fila idéntica a otra del mismo expediente (marcada en silver) |
| `formato_origen` | string | 2015_2018 o 2019_2025 |
| `hash_fila` | bigint | para detectar cambios en la carga incremental |
| `fecha_carga` | timestamp | |

Las medidas de gravedad son NULL cuando la gravedad no consta. Los porcentajes (% graves…) **no se guardan**: se calculan en la consulta como `SUM(es_grave) / SUM(n_personas con gravedad conocida)`.

**No están en gold, a propósito (minimización de datos):** calle, número, coordenadas y minuto.

### fact_ambiente_hora

| Columna | Tipo | Tipo de medida | Descripción |
|---|---|---|---|
| `fecha_key`, `hora_key` | int | | FK; juntas son la clave del grano |
| `tiempo_sk` | bigint | | FK a `dim_tiempo_atmosferico` |
| `precipitacion_mm`, `lluvia_mm`, `nieve_cm` | double | Aditiva | |
| `temperatura_c`, `humedad_pct`, `viento_kmh`, `racha_kmh` | double | No aditiva | se promedian |
| `no2_ugm3`, `pm10_ugm3`, `pm25_ugm3`, `o3_ugm3` | double | No aditiva | media de las estaciones de Madrid |
| `estaciones_no2` | int | Semiaditiva | estaciones con dato en esa hora |
| `hay_precipitacion` | int | Aditiva | 1 si precipitacion_mm > 0 (sumada = horas con lluvia) |
| `hash_fila` | bigint | | |
| `fecha_carga` | timestamp | | |

Cambio de hora de octubre: la hora 2 local aparece dos veces en Open-Meteo y se junta en una sola fila (suma para precipitación, media para el resto).

## 5. Carga

| Tabla | Estrategia |
|---|---|
| `dim_fecha`, `dim_hora`, `dim_tiempo_atmosferico` | Se regeneran enteras (overwrite); son deterministas |
| Dimensiones SCD1 | MERGE desde silver: inserta valores nuevos y actualiza atributos cambiados |
| `dim_distrito` | Carga inicial + MERGE SCD2 del lote de cambios (cierra la versión vigente y abre la nueva) |
| Hechos | MERGE por la clave del grano con `hash_fila`, para el rango de fechas de los parámetros `fecha_desde` y `fecha_hasta` |

**Prueba de idempotencia** (en `06_gold_hechos`): carga 2015-2024, después 2025 como lote nuevo y después 2025 otra vez; recuentos y `DESCRIBE HISTORY`.

## 6. Parámetros de los notebooks (widgets)

| Notebook | Widget | Por defecto |
|---|---|---|
| `05_gold_dimensiones` | `catalogo`, `esquema` | `workspace`, `proyecto_etl` |
| `06_gold_hechos` | `catalogo`, `esquema`, `fecha_desde`, `fecha_hasta`, `demo_idempotencia` | `workspace`, `proyecto_etl`, `2015-01-01`, `2025-12-31`, `no` |

## 7. Comprobaciones que debe hacer 07_gold_calidad

- **Grano único:** `id_persona` sin repetir en `fact_accidente_persona`; (`fecha_key`, `hora_key`) sin repetir en `fact_ambiente_hora`.
- **Sin claves huérfanas:** todas las FK existen en su dimensión (o son `-1`).
- **SCD2:** una sola versión con `es_actual = true` por distrito y periodos sin solaparse.
- **Sumas de control frente a silver:**
  - filas de `fact_accidente_persona` = filas de `silver_accidentes`;
  - suma de `precipitacion_mm` = suma en `silver_openmeteo` (dentro del periodo);
  - `fact_ambiente_hora` tiene 96 432 filas.
