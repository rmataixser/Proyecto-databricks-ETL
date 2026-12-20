-- Proyecto ETL · Trabajo 2 · Capa gold
-- Ejecutar en Databricks SQL o en un notebook. Catálogo y esquema del proyecto:
USE CATALOG workspace;
USE SCHEMA proyecto_etl;


-- Pregunta 1: ¿Influye la meteorología en los accidentes?


-- 1a: Accidentes por hora según el tiempo de esa hora
-- Q1a. ¿Influye la meteorología en los accidentes?
-- Accidentes por hora según el tiempo de esa hora (Open-Meteo). Se parte de TODAS las horas
-- (fact_ambiente_hora), también de las que no tienen accidentes, para no sesgar la media.
WITH acc_hora AS (
  SELECT fecha_key, hora_key, COUNT(DISTINCT num_expediente) AS accidentes
  FROM fact_accidente_persona
  GROUP BY fecha_key, hora_key
)
SELECT t.grupo_tiempo,
       COUNT(*)                                        AS horas,
       SUM(COALESCE(a.accidentes, 0))                  AS accidentes,
       ROUND(SUM(COALESCE(a.accidentes, 0)) / COUNT(*), 3) AS accidentes_por_hora
FROM fact_ambiente_hora h
JOIN dim_tiempo_atmosferico t ON h.tiempo_sk = t.tiempo_sk
LEFT JOIN acc_hora a ON h.fecha_key = a.fecha_key AND h.hora_key = a.hora_key
WHERE h.tiempo_sk <> -1
GROUP BY t.grupo_tiempo
ORDER BY accidentes_por_hora DESC;

-- Resultado:
-- | grupo_tiempo | horas | accidentes | accidentes_por_hora |
-- |--------------|-------|------------|---------------------|
-- | Lluvia       | 1063  | 2671       | 2.513               |
-- | Llovizna     | 7537  | 16582      | 2.2                 |
-- | Nubes        | 46623 | 86872      | 1.863               |
-- | Nieve        | 160   | 286        | 1.788               |
-- | Despejado    | 41038 | 71904      | 1.752               |

-- 1b: Con y sin precipitación, dentro de cada franja del día
-- Q1b. Misma comparación, pero dentro de cada franja: así no se confunde el efecto de la lluvia
-- con el de la hora (de madrugada hay menos tráfico, llueva o no).
WITH acc_hora AS (
  SELECT fecha_key, hora_key, COUNT(DISTINCT num_expediente) AS accidentes
  FROM fact_accidente_persona
  GROUP BY fecha_key, hora_key
),
horas AS (
  SELECT d.franja, h.hay_precipitacion, COALESCE(a.accidentes, 0) AS accidentes
  FROM fact_ambiente_hora h
  JOIN dim_hora d ON h.hora_key = d.hora_key
  LEFT JOIN acc_hora a ON h.fecha_key = a.fecha_key AND h.hora_key = a.hora_key
  WHERE h.hay_precipitacion IS NOT NULL
)
SELECT franja,
       COUNT_IF(hay_precipitacion = 1)                                                  AS horas_con_precipitacion,
       ROUND(SUM(IF(hay_precipitacion = 1, accidentes, 0)) / COUNT_IF(hay_precipitacion = 1), 3) AS acc_hora_con_precipitacion,
       ROUND(SUM(IF(hay_precipitacion = 0, accidentes, 0)) / COUNT_IF(hay_precipitacion = 0), 3) AS acc_hora_sin_precipitacion,
       ROUND((SUM(IF(hay_precipitacion = 1, accidentes, 0)) / COUNT_IF(hay_precipitacion = 1))
           / (SUM(IF(hay_precipitacion = 0, accidentes, 0)) / COUNT_IF(hay_precipitacion = 0)), 2) AS ratio_con_sin
FROM horas
GROUP BY franja
ORDER BY CASE franja WHEN 'Madrugada' THEN 1 WHEN 'Mañana' THEN 2 WHEN 'Tarde' THEN 3 ELSE 4 END;

-- Resultado:
-- | franja    | horas_con_precipitacion | acc_hora_con_precipitacion | acc_hora_sin_precipitacion | ratio_con_sin |
-- |-----------|-------------------------|----------------------------|----------------------------|---------------|
-- | Madrugada | 1879                    | 0.825                      | 0.607                      | 1.36          |
-- | Mañana    | 1985                    | 2.002                      | 1.741                      | 1.15          |
-- | Tarde     | 3596                    | 2.892                      | 2.704                      | 1.07          |
-- | Noche     | 1300                    | 2.783                      | 2.001                      | 1.39          |

-- **Interpretación:** con lluvia hay un 43 % más de accidentes por hora que con el cielo despejado (2,51 frente a 1,75), y con llovizna un 26 % más. El efecto se mantiene dentro de cada franja del día, desde un 7 % más por la tarde hasta un 36-39 % de madrugada y de noche, así que no se debe a que llueva más en horas de mucho tráfico. La nieve no permite sacar conclusiones porque solo hay 160 horas con nieve en 11 años y no inventaremos datos.
