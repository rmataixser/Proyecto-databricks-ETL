-- Proyecto ETL · Trabajo 2 · Capa gold
-- Ejecutar en Databricks SQL o en un notebook. Catálogo y esquema del proyecto:
USE CATALOG workspace;
USE SCHEMA proyecto_etl;

-- Pregunta 2 ¿Cuándo hay más accidentes?


-- 2a · Las 10 horas de la semana con más accidentes (función de ventana)
-- Q2a. ¿Cuándo hay más accidentes? Accidentes medios por día de la semana y hora.
-- Se divide entre el número de días de ese tipo del periodo para comparar en la misma escala.
-- RANK() es una función de ventana: ordena las 168 combinaciones día-hora.
WITH dias AS (
  SELECT dia_semana_num, COUNT(*) AS n_dias
  FROM dim_fecha WHERE fecha_key <> -1
  GROUP BY dia_semana_num
),
acc AS (
  SELECT f.dia_semana_num, f.dia_semana, a.hora_key, COUNT(DISTINCT a.num_expediente) AS accidentes
  FROM fact_accidente_persona a
  JOIN dim_fecha f ON a.fecha_key = f.fecha_key
  WHERE a.hora_key <> -1 AND a.fecha_key <> -1
  GROUP BY f.dia_semana_num, f.dia_semana, a.hora_key
)
SELECT * FROM (
  SELECT acc.dia_semana, h.tramo, acc.accidentes,
         ROUND(acc.accidentes / d.n_dias, 2)                    AS accidentes_medios_por_dia,
         RANK() OVER (ORDER BY acc.accidentes / d.n_dias DESC)  AS ranking
  FROM acc
  JOIN dias d ON acc.dia_semana_num = d.dia_semana_num
  JOIN dim_hora h ON acc.hora_key = h.hora_key
)
WHERE ranking <= 10
ORDER BY ranking;

-- Resultado:
-- | dia_semana | tramo       | accidentes | accidentes_medios_por_dia | ranking |
-- |------------|-------------|------------|---------------------------|---------|
-- | viernes    | 15:00-15:59 | 2369       | 4.13                      | 1       |
-- | viernes    | 14:00-14:59 | 2362       | 4.11                      | 2       |
-- | jueves     | 19:00-19:59 | 2072       | 3.61                      | 3       |
-- | jueves     | 14:00-14:59 | 2010       | 3.5                       | 4       |
-- | miércoles  | 19:00-19:59 | 2007       | 3.5                       | 5       |
-- | jueves     | 18:00-18:59 | 1980       | 3.45                      | 6       |
-- | miércoles  | 18:00-18:59 | 1960       | 3.41                      | 7       |
-- | martes     | 18:00-18:59 | 1958       | 3.41                      | 8       |
-- | viernes    | 16:00-16:59 | 1949       | 3.4                       | 9       |
-- | martes     | 19:00-19:59 | 1937       | 3.37                      | 10      |

-- 2b: Evolución anual este es el de función de ventana LAG
-- Q2b. Evolución año a año. LAG() trae el valor del año anterior para calcular la variación.
-- Ojo: 2015-2018 solo recoge accidentes con heridos o daños municipales (cambio de formato en 2019).
WITH anual AS (
  SELECT f.anio, COUNT(DISTINCT a.num_expediente) AS accidentes, SUM(a.n_personas) AS personas
  FROM fact_accidente_persona a
  JOIN dim_fecha f ON a.fecha_key = f.fecha_key
  WHERE a.fecha_key <> -1
  GROUP BY f.anio
)
SELECT anio, accidentes, personas,
       LAG(accidentes) OVER (ORDER BY anio) AS accidentes_anio_anterior,
       ROUND(100 * (accidentes - LAG(accidentes) OVER (ORDER BY anio)) / LAG(accidentes) OVER (ORDER BY anio), 1) AS variacion_pct
FROM anual
ORDER BY anio;

-- Resultado:
-- | anio | accidentes | personas | accidentes_anio_anterior | variacion_pct |
-- |------|------------|----------|--------------------------|---------------|
-- | 2015 | 9711       | 24676    | null                     | null          |
-- | 2016 | 10189      | 25477    | 9711                     | 4.9           |
-- | 2017 | 10409      | 26096    | 10189                    | 2.2           |
-- | 2018 | 10678      | 26463    | 10409                    | 2.6           |
-- | 2019 | 21934      | 51811    | 10678                    | 105.4         |
-- | 2020 | 14172      | 32433    | 21934                    | -35.4         |
-- | 2021 | 17952      | 41783    | 14172                    | 26.7          |
-- | 2022 | 20212      | 47053    | 17952                    | 12.6          |
-- | 2023 | 20672      | 48830    | 20212                    | 2.3           |
-- | 2024 | 20698      | 49340    | 20672                    | 0.1           |
-- | 2025 | 21688      | 51067    | 20698                    | 4.8           |

-- **Interpretación:** los accidentes se concentran en las tardes laborables: el top 10 lo encabezan los viernes de 14:00 a 16:00 (4,1 accidentes de media) y lo completan las tardes de martes a jueves de 18:00 a 20:00, sin ninguna hora de fin de semana. En la evolución anual, el salto de 2019 (+105 %) se debe al cambio de formato de los datos (hasta 2018 solo se registraban accidentes con heridos o daños municipales) y la caída de 2020 (-35 %) coincide con el COVID. Desde entonces los accidentes se han recuperado y en 2025 (21 688) están casi al nivel de 2019 (21 934).
