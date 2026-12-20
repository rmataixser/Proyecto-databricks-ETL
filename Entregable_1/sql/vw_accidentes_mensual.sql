-- Proyecto ETL · Trabajo 2 · Capa gold
-- Ejecutar en Databricks SQL o en un notebook. Catálogo y esquema del proyecto:
USE CATALOG workspace;
USE SCHEMA proyecto_etl;

-- Vista de consumo: accidentes por mes y distrito, con el tiempo y la contaminación del mes.
-- Pensada para el dashboard. Las columnas de ambiente son de toda la ciudad y se repiten en cada
-- distrito: no se deben sumar entre distritos (se suman por mes, no por distrito).
CREATE OR REPLACE VIEW vw_accidentes_mensual
COMMENT 'Gold (consumo): accidentes por mes y distrito con el tiempo y el NO2 de la ciudad en ese mes'
AS
WITH acc AS (
  SELECT f.anio, f.mes, f.anio_mes, d.cod_distrito, d.distrito,
         COUNT(DISTINCT a.num_expediente) AS accidentes,
         SUM(a.n_personas)                AS personas,
         SUM(a.es_herido)                 AS heridos,
         SUM(a.es_grave_o_fallecido)      AS graves_o_fallecidos,
         SUM(a.es_fallecido)              AS fallecidos,
         SUM(a.positivo_alcohol)          AS positivos_alcohol
  FROM fact_accidente_persona a
  JOIN dim_fecha f    ON a.fecha_key = f.fecha_key
  JOIN dim_distrito d ON a.distrito_sk = d.distrito_sk
  WHERE a.fecha_key <> -1
  GROUP BY f.anio, f.mes, f.anio_mes, d.cod_distrito, d.distrito
),
amb AS (
  SELECT f.anio_mes,
         SUM(h.hay_precipitacion)          AS horas_con_precipitacion_ciudad,
         ROUND(SUM(h.precipitacion_mm), 1) AS precipitacion_mm_ciudad,
         ROUND(AVG(h.no2_ugm3), 1)         AS no2_medio_ciudad
  FROM fact_ambiente_hora h
  JOIN dim_fecha f ON h.fecha_key = f.fecha_key
  GROUP BY f.anio_mes
)
SELECT acc.*, amb.horas_con_precipitacion_ciudad, amb.precipitacion_mm_ciudad, amb.no2_medio_ciudad
FROM acc LEFT JOIN amb ON acc.anio_mes = amb.anio_mes;

-- Comprobación: totales por año de la vista
-- SELECT anio, SUM(accidentes) AS accidentes, SUM(personas) AS personas, SUM(fallecidos) AS fallecidos
-- FROM vw_accidentes_mensual GROUP BY anio ORDER BY anio;
-- Resultado:
-- | anio | accidentes | personas | fallecidos |
-- |------|------------|----------|------------|
-- | 2015 | 9711       | 24676    | 24         |
-- | 2016 | 10189      | 25477    | 35         |
-- | 2017 | 10409      | 26096    | 27         |
-- | 2018 | 10678      | 26463    | 37         |
-- | 2019 | 21934      | 51811    | 34         |
-- | 2020 | 14172      | 32433    | 34         |
-- | 2021 | 17952      | 41783    | 28         |
-- | 2022 | 20212      | 47053    | 22         |
-- | 2023 | 20672      | 48830    | 26         |
-- | 2024 | 20698      | 49340    | 29         |
-- | 2025 | 21688      | 51067    | 34         |
