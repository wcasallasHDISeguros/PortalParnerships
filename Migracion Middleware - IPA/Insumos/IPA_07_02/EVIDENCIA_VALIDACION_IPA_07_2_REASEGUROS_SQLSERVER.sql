/* =============================================================================
   HDI Colombia - Middleware | Migracion SQL Server a Amazon Redshift
   IPA-07-2 Reaseguros - Evidencia de la tarea 08_1 Cargue IPA
   Ingeniero: Wilson Casallas Castro | Proveedor: Kibernum
   Periodo de prueba: 202611
   Consulta SOLO LECTURA - SQL SERVER (base liberty).
   Ejecutar inmediatamente despues de IPA-07-2, antes de otro proceso IPA
   que pueda usar las tablas compartidas ipa.dwh_dia / ipa.dwh_valida.

   Resultado de referencia de REDSHIFT reportado por el usuario (no resultado de SQL Server):
   Tabla                     Registros ExtractID        Positivos         Negativos Balance Nulos
   secuencia_extract_id              1         1             NULL              NULL    NULL  NULL
   dwh_dia                        6685         1     759280213838     -759280213838       0     0
   dwh_reaseguros_dia              6685         1     759280213838     -759280213838       0     0
   dwh_reaseguros_h                6685         1     759280213838     -759280213838       0     0
   dwh_valida                    12364         1    2029388169245    -2029388169245       0     0
   dwh_reaseguros_valida          12364         1    2029388169245    -2029388169245       0     0

   OK: hay datos, cantidad de ExtractID coincide con secuencia, saldo global
   cero, sin GLAccount nulo y sin diferencia de conteo/importe positivo/negativo
   respecto de su tabla de trabajo. En cada tabla de trabajo, la referencia
   es ella misma: su OK valida sus controles globales, no conciliacion externa.
   Las cantidades e importes brutos de interfaz y validacion no se comparan
   entre si porque se agrupan a distinto nivel.
   Este control agregado NO reemplaza la conciliacion por movimiento/cuenta
   ni la comparacion entre SQL Server y Redshift.
   Tablas diarias y de trabajo: solo comparables si contienen el mismo periodo
   y corresponden a la misma fuente de datos. Si estan vacias, no volver a
   ejecutar el proceso productivo solo para obtener evidencia.
   ========================================================================== */

;WITH parametro AS (
    SELECT CAST(202611 AS INT) AS periodo
),
movimientos AS (
    SELECT 2 AS orden, extractid, sapglaccount, sapamount
    FROM liberty.ipa.dwh_dia
    WHERE periodo_contable = (SELECT periodo FROM parametro)
      AND sapextractname = 'COLReaseguros'

    UNION ALL

    SELECT 3, extractid, sapglaccount, sapamount
    FROM liberty.ipa.dwh_reaseguros_dia
    WHERE periodo_contable = (SELECT periodo FROM parametro)

    UNION ALL

    SELECT 4, extractid, sapglaccount, sapamount
    FROM liberty.ipa.dwh_reaseguros_h
    WHERE periodo_contable = (SELECT periodo FROM parametro)

    UNION ALL

    SELECT 5, extractid, sapglaccount, sapamount
    FROM liberty.ipa.dwh_valida
    WHERE periodo_contable = (SELECT periodo FROM parametro)
      AND sapextractname = 'COLReaseguros'

    UNION ALL

    SELECT 6, extractid, sapglaccount, sapamount
    FROM liberty.ipa.dwh_reaseguros_valida
    WHERE periodo_contable = (SELECT periodo FROM parametro)
),
importes AS (
    SELECT orden, extractid, sapglaccount,
           CAST(sapamount AS NUMERIC(38,0)) AS valor
    FROM movimientos
),
tablas AS (
    SELECT 2 AS orden, 'ipa.dwh_dia' AS tabla
    UNION ALL SELECT 3, 'ipa.dwh_reaseguros_dia'
    UNION ALL SELECT 4, 'ipa.dwh_reaseguros_h'
    UNION ALL SELECT 5, 'ipa.dwh_valida'
    UNION ALL SELECT 6, 'ipa.dwh_reaseguros_valida'
),
secuencia AS (
    SELECT
        COUNT_BIG(*) AS cantidad_registros,
        COUNT_BIG(DISTINCT extractid) AS cantidad_extractid
    FROM liberty.ipa.secuencia_extract_id
    WHERE interfaz = 'COLREASEGUROS'
      AND periodo_contable = (SELECT periodo FROM parametro)
),
resumen AS (
    SELECT
        t.orden,
        t.tabla,
        COUNT_BIG(i.orden) AS cantidad_registros,
        COUNT_BIG(DISTINCT i.extractid) AS cantidad_extractid,
        SUM(CASE WHEN i.valor > 0 THEN i.valor ELSE 0 END) AS valor_positivo,
        SUM(CASE WHEN i.valor < 0 THEN i.valor ELSE 0 END) AS valor_negativo,
        SUM(i.valor) AS balance_contable,
        COUNT_BIG(CASE WHEN i.orden IS NOT NULL AND i.sapglaccount IS NULL
                   THEN 1 END) AS cuentas_nulas
    FROM tablas t
    LEFT JOIN importes i ON t.orden = i.orden
    GROUP BY t.orden, t.tabla
),
evidencia AS (
    SELECT
        1 AS orden,
        'ipa.secuencia_extract_id' AS tabla,
        s.cantidad_registros,
        s.cantidad_extractid,
        CAST(NULL AS NUMERIC(38,0)) AS valor_positivo,
        CAST(NULL AS NUMERIC(38,0)) AS valor_negativo,
        CAST(NULL AS NUMERIC(38,0)) AS balance_contable,
        CAST(NULL AS BIGINT) AS cuentas_nulas,
        CAST(NULL AS BIGINT) AS dif_registros,
        CAST(NULL AS NUMERIC(38,0)) AS dif_positivos,
        CAST(NULL AS NUMERIC(38,0)) AS dif_negativos,
        CASE WHEN s.cantidad_registros > 0
                  AND s.cantidad_registros = s.cantidad_extractid
             THEN 'OK' ELSE 'REVISAR' END AS estado
    FROM secuencia s

    UNION ALL

    SELECT
        r.orden,
        r.tabla,
        r.cantidad_registros,
        r.cantidad_extractid,
        r.valor_positivo,
        r.valor_negativo,
        r.balance_contable,
        r.cuentas_nulas,
        r.cantidad_registros - b.cantidad_registros,
        r.valor_positivo - b.valor_positivo,
        r.valor_negativo - b.valor_negativo,
        CASE
            WHEN r.cantidad_registros > 0
             AND s.cantidad_registros > 0
             AND s.cantidad_registros = s.cantidad_extractid
             AND r.cantidad_extractid = s.cantidad_extractid
             AND r.balance_contable = 0
             AND r.cuentas_nulas = 0
             AND r.cantidad_registros = b.cantidad_registros
             AND r.valor_positivo = b.valor_positivo
             AND r.valor_negativo = b.valor_negativo
             AND b.balance_contable = 0
             AND b.cuentas_nulas = 0
            THEN 'OK'
            ELSE 'REVISAR'
        END
    FROM resumen r
    JOIN resumen b
      ON b.orden = CASE WHEN r.orden IN (2,3,4) THEN 2 ELSE 5 END
    CROSS JOIN secuencia s
)
SELECT
    p.periodo AS periodo_contable,
    e.tabla,
    e.cantidad_registros,
    e.cantidad_extractid,
    e.valor_positivo,
    e.valor_negativo,
    e.balance_contable,
    e.cuentas_nulas,
    e.dif_registros,
    e.dif_positivos,
    e.dif_negativos,
    e.estado
FROM evidencia e
CROSS JOIN parametro p
ORDER BY e.orden;
