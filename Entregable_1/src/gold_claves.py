"""Claves subrogadas de la capa gold.

Las usan 05_gold_dimensiones (al crear cada dimensión) y 06_gold_hechos (al cargar los hechos),
así que tienen que dar exactamente el mismo número para los mismos valores.

Se usa xxhash64 sobre la clave de negocio: es determinista (la misma fila tiene siempre la misma
clave aunque se recargue la tabla), no necesita consultar la dimensión para resolver la clave y
facilita que la carga de los hechos sea idempotente.
"""
from pyspark.sql import Column, functions as F

DESCONOCIDO = -1          # clave del miembro desconocido en todas las dimensiones
TEXTO_DESCONOCIDO = "Desconocido"
_NULO = "~"               # marcador de NULL dentro del hash (un NULL no cambia xxhash64)


def clave_subrogada(*columnas: str) -> Column:
    """xxhash64 de las columnas de la clave de negocio.

    Si todas son NULL, la fila no tiene dato y se asigna el miembro desconocido (-1).
    """
    valores = [F.coalesce(F.col(c).cast("string"), F.lit(_NULO)) for c in columnas]
    todas_nulas = F.lit(True)
    for c in columnas:
        todas_nulas = todas_nulas & F.col(c).isNull()
    return F.when(todas_nulas, F.lit(DESCONOCIDO).cast("bigint")).otherwise(F.xxhash64(*valores))


def clave_fecha(columna: str) -> Column:
    """Clave de dim_fecha: AAAAMMDD como entero (20230314). -1 si no hay fecha."""
    return F.coalesce(F.date_format(F.col(columna), "yyyyMMdd").cast("int"), F.lit(DESCONOCIDO))


def clave_hora(columna: str) -> Column:
    """Clave de dim_hora: la propia hora (0-23). -1 si no hay hora."""
    return F.coalesce(F.col(columna).cast("int"), F.lit(DESCONOCIDO))
