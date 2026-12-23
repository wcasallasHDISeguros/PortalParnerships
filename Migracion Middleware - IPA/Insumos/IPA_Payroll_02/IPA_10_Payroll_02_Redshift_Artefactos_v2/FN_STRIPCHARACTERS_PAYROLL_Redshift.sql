-- HDI Colombia | Middleware | IPA-10-2 Payroll
-- Migracion SQL Server a Amazon Redshift | Kibernum | Wilson Casallas Castro
-- Fecha: 2026-12-23
-- Base de datos: liberty | Esquema: apoyo (debe existir).
-- UDF especializada para el patron de Payroll; no implementa otros patrones.
-- El original usa PATINDEX + STUFF para eliminar caracteres seleccionados.
-- Validar equivalencia de la collation de SQL Server antes de usar en produccion.
CREATE OR REPLACE FUNCTION apoyo.fn_stripcharacters_payroll(
    VARCHAR
)
RETURNS VARCHAR
IMMUTABLE
AS $$
    SELECT REGEXP_REPLACE(
        $1,
        '[^a-zA-Z0-9()./*_ -]',
        ''
    )
$$ LANGUAGE SQL;

-- Prueba de solo lectura.
SELECT apoyo.fn_stripcharacters_payroll(
    'Nómina #123 @HDI / (COL)-01'
) AS resultado;
