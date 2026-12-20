-- Proyecto ETL · Trabajo 2 · Capa gold
-- Ejecutar en Databricks SQL o en un notebook. Catálogo y esquema del proyecto:
USE CATALOG workspace;
USE SCHEMA proyecto_etl;

-- Pregunta 3: ¿La contaminación sigue el mismo ritmo que los accidentes?


-- 3a: Perfil horario: accidentes y NO2 a lo largo del día
-- Q3a. ¿La contaminación sigue el mismo ritmo que los accidentes?
-- Para cada hora del día: accidentes medios por día y NO2 medio de la ciudad.
-- El NO2 es una medida no aditiva: se promedia, nunca se suma.
WITH acc AS (
  SELECT hora_key, COUNT(DISTINCT num_expediente) AS accidentes
  FROM fact_accidente_persona
  WHERE hora_key <> -1
  GROUP BY hora_key
),
amb AS (
  SELECT hora_key, COUNT(DISTINCT fecha_key) AS dias, AVG(no2_ugm3) AS no2
  FROM fact_ambiente_hora
  GROUP BY hora_key
)
SELECT amb.hora_key AS hora,
       ROUND(COALESCE(acc.accidentes, 0) / amb.dias, 2) AS accidentes_medios_por_dia,
       ROUND(amb.no2, 1)                                AS no2_medio_ugm3
FROM amb LEFT JOIN acc ON amb.hora_key = acc.hora_key
ORDER BY hora;

-- Resultado:
-- | hora | accidentes_medios_por_dia | no2_medio_ugm3 |
-- |------|---------------------------|----------------|
-- | 0    | 1.02                      | 35.6           |
-- | 1    | 0.75                      | 29.9           |
-- | 2    | 0.6                       | 24.9           |
-- | 3    | 0.48                      | 21.6           |
-- | 4    | 0.41                      | 20.0           |
-- | 5    | 0.49                      | 20.6           |
-- | 6    | 0.75                      | 26.5           |
-- | 7    | 1.27                      | 38.1           |
-- | 8    | 2.07                      | 43.8           |
-- | 9    | 2.46                      | 40.6           |
-- | 10   | 1.97                      | 34.4           |
-- | 11   | 2.05                      | 30.4           |
-- | 12   | 2.32                      | 27.8           |
-- | 13   | 2.62                      | 25.5           |
-- | 14   | 3.05                      | 23.6           |
-- | 15   | 2.77                      | 22.0           |
-- | 16   | 2.54                      | 22.4           |
-- | 17   | 2.66                      | 26.0           |
-- | 18   | 2.89                      | 31.9           |
-- | 19   | 2.97                      | 38.3           |
-- | 20   | 2.82                      | 44.0           |
-- | 21   | 2.33                      | 47.8           |
-- | 22   | 1.78                      | 46.6           |
-- | 23   | 1.34                      | 41.3           |

-- 3b: Correlación entre accidentes y NO2
-- Q3b. Correlación de Pearson (CORR) entre accidentes y NO2 a dos niveles:
--   · perfil horario: las 24 horas del día (¿tienen la misma forma las dos curvas?);
--   · días: un punto por día. Solo 2019-2025, con un único formato de datos de accidentes,
--     porque el cambio de formato y la bajada del NO2 con los años crearían una correlación falsa.
WITH perfil AS (
  SELECT amb.hora_key, COALESCE(acc.accidentes, 0) / amb.dias AS accidentes, amb.no2
  FROM (SELECT hora_key, COUNT(DISTINCT fecha_key) AS dias, AVG(no2_ugm3) AS no2 FROM fact_ambiente_hora GROUP BY hora_key) amb
  LEFT JOIN (SELECT hora_key, COUNT(DISTINCT num_expediente) AS accidentes FROM fact_accidente_persona
             WHERE hora_key <> -1 GROUP BY hora_key) acc ON amb.hora_key = acc.hora_key
),
diario AS (
  SELECT f.fecha_key, f.es_laborable, COALESCE(a.accidentes, 0) AS accidentes, m.no2
  FROM dim_fecha f
  JOIN (SELECT fecha_key, AVG(no2_ugm3) AS no2 FROM fact_ambiente_hora GROUP BY fecha_key) m ON f.fecha_key = m.fecha_key
  LEFT JOIN (SELECT fecha_key, COUNT(DISTINCT num_expediente) AS accidentes FROM fact_accidente_persona
             GROUP BY fecha_key) a ON f.fecha_key = a.fecha_key
  WHERE f.anio >= 2019 AND m.no2 IS NOT NULL
)
SELECT 'Perfil horario (24 horas)' AS nivel, COUNT(*) AS puntos, ROUND(CORR(accidentes, no2), 2) AS correlacion FROM perfil
UNION ALL
SELECT 'Días 2019-2025 (todos)', COUNT(*), ROUND(CORR(accidentes, no2), 2) FROM diario
UNION ALL
SELECT 'Días laborables 2019-2025', COUNT(*), ROUND(CORR(accidentes, no2), 2) FROM diario WHERE es_laborable
UNION ALL
SELECT 'Fines de semana y festivos 2019-2025', COUNT(*), ROUND(CORR(accidentes, no2), 2) FROM diario WHERE NOT es_laborable;

-- Resultado:
-- | nivel                                | puntos | correlacion |
-- |--------------------------------------|--------|-------------|
-- | Perfil horario (24 horas)            | 24     | 0.26        |
-- | Días 2019-2025 (todos)               | 2557   | 0.23        |
-- | Días laborables 2019-2025            | 1743   | 0.15        |
-- | Fines de semana y festivos 2019-2025 | 814    | 0.22        |

-- **Interpretación:** la contaminación no sigue el mismo ritmo que los accidentes: los dos son mínimos de madrugada, pero a las 14:00, cuando hay más accidentes (3,05 de media), el NO2 está casi en su mínimo (23,6), y sus picos llegan a las 8:00 y a las 21:00. La correlación es débil a todos los niveles: 0,26 en el perfil de 24 horas y entre 0,15 y 0,23 día a día en 2019-2025. Aunque los dos dependan del tráfico, el NO2 no sirve para anticipar cuándo habrá más accidentes.
