-- Proyecto ETL · Trabajo 2 · Capa gold
-- Ejecutar en Databricks SQL o en un notebook. Catálogo y esquema del proyecto:
USE CATALOG workspace;
USE SCHEMA proyecto_etl;

-- Pregunta 5: ¿Qué se asocia a los accidentes más graves?


-- 5: procentaje de heridos graves o fallecidos según cada factor
-- Q5. ¿Qué se asocia a los accidentes más graves?
-- % de personas graves o fallecidas = SUM(es_grave_o_fallecido) / personas con gravedad conocida.
-- Es un ratio de sumas (medida no aditiva calculada en la consulta), nunca una media de porcentajes.
-- Solo personas con gravedad conocida y grupos con al menos 200 personas, para no sacar
-- conclusiones de muestras pequeñas. RANK() ordena los valores dentro de cada factor.
WITH base AS (
  SELECT a.es_grave_o_fallecido AS grave, a.positivo_alcohol,
         v.categoria_vehiculo, t.grupo_accidente, h.franja, p.tipo_persona
  FROM fact_accidente_persona a
  JOIN dim_vehiculo v       ON a.vehiculo_sk = v.vehiculo_sk
  JOIN dim_tipo_accidente t ON a.tipo_accidente_sk = t.tipo_accidente_sk
  JOIN dim_hora h           ON a.hora_key = h.hora_key
  JOIN dim_perfil_persona p ON a.perfil_sk = p.perfil_sk
  WHERE a.es_grave_o_fallecido IS NOT NULL
),
factores AS (
  SELECT 'Vehículo' AS factor, categoria_vehiculo AS valor, grave FROM base
  UNION ALL SELECT 'Tipo de accidente', grupo_accidente, grave FROM base
  UNION ALL SELECT 'Tipo de persona', tipo_persona, grave FROM base
  UNION ALL SELECT 'Franja horaria', franja, grave FROM base
  UNION ALL SELECT 'Alcohol', CASE positivo_alcohol WHEN 1 THEN 'Positivo' WHEN 0 THEN 'Negativo' END, grave FROM base
)
SELECT factor, valor,
       COUNT(*)                         AS personas,
       SUM(grave)                       AS graves_o_fallecidos,
       ROUND(100 * SUM(grave) / COUNT(*), 2) AS pct_graves_o_fallecidos,
       RANK() OVER (PARTITION BY factor ORDER BY SUM(grave) / COUNT(*) DESC) AS ranking
FROM factores
WHERE valor IS NOT NULL AND valor <> 'Desconocido'
GROUP BY factor, valor
HAVING COUNT(*) >= 200
ORDER BY factor, ranking;

-- Resultado:
-- | factor            | valor                        | personas | graves_o_fallecidos | pct_graves_o_fallecidos | ranking |
-- |-------------------|------------------------------|----------|---------------------|-------------------------|---------|
-- | Alcohol           | Positivo                     | 4760     | 122                 | 2.56                    | 1       |
-- | Alcohol           | Negativo                     | 172355   | 3674                | 2.13                    | 2       |
-- | Franja horaria    | Madrugada                    | 18090    | 824                 | 4.56                    | 1       |
-- | Franja horaria    | Mañana                       | 64843    | 1971                | 3.04                    | 2       |
-- | Franja horaria    | Noche                        | 51716    | 1527                | 2.95                    | 3       |
-- | Franja horaria    | Tarde                        | 141020   | 3378                | 2.4                     | 4       |
-- | Tipo de accidente | Atropello                    | 32573    | 2458                | 7.55                    | 1       |
-- | Tipo de accidente | Choque contra obstáculo fijo | 12398    | 509                 | 4.11                    | 2       |
-- | Tipo de accidente | Caída                        | 26021    | 1011                | 3.89                    | 3       |
-- | Tipo de accidente | Vuelco                       | 1100     | 40                  | 3.64                    | 4       |
-- | Tipo de accidente | Otro                         | 3002     | 64                  | 2.13                    | 5       |
-- | Tipo de accidente | Colisión                     | 200571   | 3617                | 1.8                     | 6       |
-- | Tipo de persona   | Peatón                       | 17018    | 2440                | 14.34                   | 1       |
-- | Tipo de persona   | Conductor                    | 203626   | 4574                | 2.25                    | 2       |
-- | Tipo de persona   | Pasajero                     | 55025    | 686                 | 1.25                    | 3       |
-- | Vehículo          | Motocicleta                  | 45523    | 3326                | 7.31                    | 1       |
-- | Vehículo          | Bicicleta y VMP              | 12141    | 615                 | 5.07                    | 2       |
-- | Vehículo          | Ciclomotor                   | 6062     | 306                 | 5.05                    | 3       |
-- | Vehículo          | Otros                        | 2505     | 71                  | 2.83                    | 4       |
-- | Vehículo          | Autobús                      | 9710     | 198                 | 2.04                    | 5       |
-- | Vehículo          | Camión                       | 4381     | 66                  | 1.51                    | 6       |
-- | Vehículo          | Furgoneta                    | 14536    | 173                 | 1.19                    | 7       |
-- | Vehículo          | Turismo                      | 173555   | 1702                | 0.98                    | 8       |

-- **Interpretación:** la gravedad depende sobre todo de lo expuesto que va la persona: los peatones acaban graves o fallecidos en el 14,3 % de los casos (6 veces más que los conductores) y los atropellos en el 7,6 % (4 veces más que las colisiones). Por vehículo, la moto (7,3 %) multiplica por más de 7 el riesgo del turismo (1,0 %), y bicicletas, VMP y ciclomotores rondan el 5 %. La madrugada casi duplica la gravedad de la tarde (4,6 % frente a 2,4 %), aunque haya muchos menos accidentes, y el alcohol apenas marca diferencia (2,6 % frente a 2,1 %), con la limitación de que solo consta en parte de las personas.
