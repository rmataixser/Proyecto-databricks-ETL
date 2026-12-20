-- Proyecto ETL · Trabajo 2 · Capa gold
-- Ejecutar en Databricks SQL o en un notebook. Catálogo y esquema del proyecto:
USE CATALOG workspace;
USE SCHEMA proyecto_etl;

-- Pregunta 4: ¿Cómo ha cambiado el distrito Centro con las restricciones al tráfico?


-- 4a: Centro según el régimen de tráfico vigente el día del accidente (SCD2)
-- Q4a. ¿Cómo ha cambiado el distrito Centro con las restricciones al tráfico?
-- SCD2: cada accidente de Centro se cuenta con el régimen que tenía el distrito EL DÍA DEL ACCIDENTE
-- (la versión de dim_distrito a la que apunta el hecho). Para cada periodo se compara con el resto
-- de Madrid en las mismas fechas: el % de Centro sobre el total de la ciudad aísla el efecto de la
-- restricción del cambio de formato de 2019 y de la COVID, que afectan a toda la ciudad.
WITH periodos AS (
  SELECT regimen_trafico, valido_desde AS desde, LEAST(valido_hasta, DATE'2025-12-31') AS hasta
  FROM dim_distrito
  WHERE cod_distrito = 1
),
centro AS (
  SELECT d.regimen_trafico, COUNT(DISTINCT a.num_expediente) AS accidentes_centro
  FROM fact_accidente_persona a
  JOIN dim_distrito d ON a.distrito_sk = d.distrito_sk
  WHERE d.cod_distrito = 1
  GROUP BY d.regimen_trafico
),
resto AS (
  SELECT p.regimen_trafico, COUNT(DISTINCT a.num_expediente) AS accidentes_resto
  FROM fact_accidente_persona a
  JOIN dim_fecha f    ON a.fecha_key = f.fecha_key
  JOIN dim_distrito d ON a.distrito_sk = d.distrito_sk
  JOIN periodos p     ON f.fecha BETWEEN p.desde AND p.hasta
  WHERE d.cod_distrito <> 1
  GROUP BY p.regimen_trafico
)
SELECT p.regimen_trafico AS regimen_en_centro, p.desde, p.hasta,
       DATEDIFF(p.hasta, p.desde) + 1                                        AS dias,
       c.accidentes_centro,
       ROUND(c.accidentes_centro / (DATEDIFF(p.hasta, p.desde) + 1), 2)      AS centro_por_dia,
       ROUND(r.accidentes_resto / (DATEDIFF(p.hasta, p.desde) + 1), 2)       AS resto_por_dia,
       ROUND(100 * c.accidentes_centro / (c.accidentes_centro + r.accidentes_resto), 2) AS pct_centro_sobre_madrid
FROM periodos p
JOIN centro c ON p.regimen_trafico = c.regimen_trafico
JOIN resto r  ON p.regimen_trafico = r.regimen_trafico
ORDER BY p.desde;

-- Resultado:
-- | regimen_en_centro      | desde      | hasta      | dias | accidentes_centro | centro_por_dia | resto_por_dia | pct_centro_sobre_madrid |
-- |------------------------|------------|------------|------|-------------------|----------------|---------------|-------------------------|
-- | Sin restricción        | 2015-01-01 | 2018-11-29 | 1429 | 2906              | 2.03           | 26.07         | 7.24                    |
-- | Madrid Central         | 2018-11-30 | 2021-09-21 | 1027 | 2767              | 2.69           | 44.69         | 5.69                    |
-- | ZBEDEP Distrito Centro | 2021-09-22 | 2025-12-31 | 1562 | 5500              | 3.52           | 53.77         | 6.15                    |

-- 4b: Histórico frente a actual: por qué hace falta la SCD2
-- Q4b. Los mismos accidentes de Centro clasificados de dos formas:
--   · histórico (SCD2): régimen vigente el día del accidente;
--   · actual (como si fuera SCD1): régimen de hoy, el de la versión con es_actual = true.
-- Con el criterio actual todos los accidentes parecen ocurridos con la ZBEDEP: se pierde la historia.
SELECT 'Histórico (SCD2): régimen el día del accidente' AS criterio, d.regimen_trafico,
       COUNT(DISTINCT a.num_expediente) AS accidentes
FROM fact_accidente_persona a
JOIN dim_distrito d ON a.distrito_sk = d.distrito_sk
WHERE d.cod_distrito = 1
GROUP BY d.regimen_trafico
UNION ALL
SELECT 'Actual (como SCD1): régimen de hoy', hoy.regimen_trafico, COUNT(DISTINCT a.num_expediente)
FROM fact_accidente_persona a
JOIN dim_distrito d   ON a.distrito_sk = d.distrito_sk
JOIN dim_distrito hoy ON hoy.cod_distrito = d.cod_distrito AND hoy.es_actual
WHERE d.cod_distrito = 1
GROUP BY hoy.regimen_trafico
ORDER BY criterio, accidentes DESC;

-- Resultado:
-- | criterio                                       | regimen_trafico        | accidentes |
-- |------------------------------------------------|------------------------|------------|
-- | Actual (como SCD1): régimen de hoy             | ZBEDEP Distrito Centro | 11173      |
-- | Histórico (SCD2): régimen el día del accidente | ZBEDEP Distrito Centro | 5500       |
-- | Histórico (SCD2): régimen el día del accidente | Sin restricción        | 2906       |
-- | Histórico (SCD2): régimen el día del accidente | Madrid Central         | 2767       |

-- **Interpretación:** el peso de Centro en los accidentes de Madrid bajó del 7,24 % al 5,69 % con Madrid Central y se sitúa en el 6,15 % con la ZBEDEP. Se compara el porcentaje y no los accidentes diarios, ya que estos aumentan por el cambio de formato de 2019 y la recuperación tras la COVID. Los resultados deben tomarse con cautela porque el periodo sin restricciones solo recoge el formato antiguo. La SCD2 permite conservar el histórico: de los 11.173 accidentes, 2.906 corresponden a sin restricción, 2.767 a Madrid Central y 5.500 a ZBEDEP.
