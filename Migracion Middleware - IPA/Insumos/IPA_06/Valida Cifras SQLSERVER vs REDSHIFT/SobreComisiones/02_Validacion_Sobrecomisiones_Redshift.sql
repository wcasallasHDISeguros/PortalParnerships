/*
VALIDACION DE CIFRAS | AMAZON REDSHIFT
Ejecutar en liberty, sobre las tablas de pruebas cargadas por SSIS.
Solo lectura; no ejecuta el procedimiento ni modifica tablas.
Se filtra por periodo (NO por fecha_cargue_fuente), para reproducir
el alcance original del SP de validacion y mostrar todos sus cortes.
Verificar que las tablas correspondan a la ejecucion de prueba.
Los totales entre monedas son controles tecnicos, no importes convertidos.
*/
WITH
movimientos AS (
    SELECT '01. DWH_VALIDA' AS etapa,
        periodo_contable,
        fecha_cargue_fuente,
        extractid,
        sapcompanycode,
        sapcurrencykey,
        sapglaccount,
        CAST(sapamount AS NUMERIC(38,0)) AS importe
    FROM ipa_pruebas.dwh_valida
    WHERE periodo_contable = 202605

    UNION ALL

    SELECT '02. DWH_SOBRECOMISIONES_VALIDA' AS etapa,
        periodo_contable,
        fecha_cargue_fuente,
        extractid,
        sapcompanycode,
        sapcurrencykey,
        sapglaccount,
        CAST(sapamount AS NUMERIC(38,0)) AS importe
    FROM ipa_pruebas.dwh_sobrecomisiones_valida
    WHERE periodo_contable = 202605
)
-- Mismas columnas, niveles y orden en SQL Server y Redshift.
SELECT
    etapa,
    CASE
        WHEN GROUPING(periodo_contable) = 1 THEN 1
        WHEN GROUPING(sapglaccount) = 1 THEN 2
        ELSE 3
    END AS nivel_orden,
    CASE
        WHEN GROUPING(periodo_contable) = 1 THEN 'TOTAL_ETAPA'
        WHEN GROUPING(sapglaccount) = 1 THEN 'CORTE_COMPANIA_MONEDA'
        ELSE 'CUENTA_CONTABLE'
    END AS nivel,
    periodo_contable,
    fecha_cargue_fuente,
    extractid,
    sapcompanycode,
    sapcurrencykey,
    sapglaccount,
    COUNT(*) AS cantidad_registros,
    COUNT(*) - COUNT(importe) AS importes_nulos,
    SUM(CASE WHEN importe > 0 THEN importe ELSE CAST(0 AS NUMERIC(38,0)) END) AS suma_positiva,
    SUM(CASE WHEN importe < 0 THEN importe ELSE CAST(0 AS NUMERIC(38,0)) END) AS suma_negativa,
    SUM(importe) AS suma_neta,
    SUM(ABS(importe)) AS suma_absoluta
FROM movimientos
GROUP BY GROUPING SETS (
    (etapa),
    (etapa, periodo_contable, fecha_cargue_fuente, extractid,
     sapcompanycode, sapcurrencykey),
    (etapa, periodo_contable, fecha_cargue_fuente, extractid,
     sapcompanycode, sapcurrencykey, sapglaccount)
)
ORDER BY etapa, nivel_orden, periodo_contable, fecha_cargue_fuente,
         extractid, sapcompanycode, sapcurrencykey, sapglaccount;
