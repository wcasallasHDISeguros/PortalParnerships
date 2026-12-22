/*-------------------------------------------------------------------------------------------
  IPA.PRO_SOBRECOMISIONES - Historial de cambios

  2026/12/10 - Migración SQL Server a Amazon Redshift
  Sección 2. Cargue data - Generación de SAPSequence.

  SQL Server original:
    ROW_NUMBER() OVER (PARTITION BY b.periodo_contable, ex.ExtractID
                       ORDER BY b.SAPDocumentDate) - 1

  Motivo del cambio:
    SAPDocumentDate se calcula con GETDATE() y es constante durante la consulta.
    Redshift genera el error:
    "constant expressions are not supported in order by clauses".

  Solución aplicada:
    Ordenar ROW_NUMBER() por las dimensiones contables del GROUP BY original
    (cuenta SAP, transacción, ledger, moneda, área de negocio, centro de
    beneficio, centro de costos, contraparte, código RI, canal, cuenta local
    SAP y bloque contable).

  Impacto:
    Se conserva la numeración consecutiva desde cero por periodo_contable
    y ExtractID. No se modifican los JOIN, las homologaciones, las agrupaciones
    ni los importes contables por este ajuste. El SAPSequence asignado a cada
    movimiento puede diferir del original, cuyo orden entre fechas iguales
    no era determinista.

  Validación pendiente:
    Confirmar que pro_sobrecomisiones_valida y la interfaz SAP no dependan
    de un orden específico. Comparar los movimientos e importes sin usar
    SAPSequence como llave de comparación y validar la secuencia por separado.
-------------------------------------------------------------------------------------------*/

CREATE OR REPLACE PROCEDURE ipa.pro_sobrecomisiones(
	p_periodo              integer,
	p_fecha_cargue_fuente  varchar(20)
)
LANGUAGE plpgsql
AS $$
DECLARE
	v_cnt      bigint;
	v_suma     numeric(18,0);
	v_detalle  varchar(65535);
	v_total_detalle bigint;
BEGIN

	RAISE INFO 'IPA.PRO_SOBRECOMISIONES % / %', p_periodo, p_fecha_cargue_fuente;

/*-----------------------------------------------------------------------------
  1.1 Borrar datos existentes
-----------------------------------------------------------------------------*/
	DELETE FROM ipa.dwh_sobrecomisiones_h
	WHERE periodo_contable = p_periodo;

	DELETE FROM ipa.secuencia_extract_id
	WHERE interfaz = 'COLSOBRECOMISIONES'
	  AND periodo_contable = p_periodo;

/*-----------------------------------------------------------------------------
  1.2 Insertar registro(s) en la tabla de control
	  Un ExtractID por SAPCompanyCode distinto, incrementando 1 segundo
	  respecto de fecha_cargue_fuente.
-----------------------------------------------------------------------------*/
	INSERT INTO ipa.secuencia_extract_id (
		interfaz, extractid, periodo_contable, fecha_cargue_fuente, sapcompanycode
	)
	SELECT 'COLSOBRECOMISIONES'
		 , to_char(
			   dateadd(second, cast(n.rn AS integer),
				   (substring(p_fecha_cargue_fuente, 1, 4) || '-' ||
					substring(p_fecha_cargue_fuente, 5, 2) || '-' ||
					substring(p_fecha_cargue_fuente, 7, 2) || ' ' ||
					substring(p_fecha_cargue_fuente, 10, 2) || ':' ||
					substring(p_fecha_cargue_fuente, 12, 2) || ':' ||
					substring(p_fecha_cargue_fuente, 14, 2))::timestamp
			   ), 'YYYYMMDD_HH24MISS')
		 , p_periodo
		 , p_fecha_cargue_fuente
		 , n.sapcompanycode
	FROM (
		SELECT e.sapcompanycode
			 , row_number() OVER (ORDER BY e.sapcompanycode) - 1 AS rn
		FROM (
			SELECT DISTINCT hc.mapped_sapcompanycode AS sapcompanycode
			FROM middleware.dwh_sobrecomisiones_h b
			LEFT JOIN ipa.homologa_company hc
				   ON b.compania = hc.compania
			WHERE b.periodo_contable = p_periodo
			  AND to_char(b.fecha_ejecucion_dwh, 'YYYYMMDD_HH24MISS') = p_fecha_cargue_fuente
		) e
	) n;

/*-----------------------------------------------------------------------------
  2. Cargue data
-----------------------------------------------------------------------------*/
	TRUNCATE TABLE ipa.dwh_dia;

	INSERT INTO ipa.dwh_dia (
		SAPExtractName
	  , ExtractID
	  , SAPSequence
	  , SAPRecordCount
	  , SAPTransactionCode
	  , SAPLedger
	  , SAPCompanyCode
	  , SAPDocumentDate
	  , SAPPostingDate
	  , SAPExchangeRate
	  , SAPDocumentType
	  , SAPReference
	  , SAPCurrencyKey
	  , SAPDocumentHeaderText
	  , SAPReversalReason
	  , SAPReversalDate
	  , SAPGLAccount
	  , SAPBusinessArea
	  , SAPProfitCenter
	  , SAPCostCenter
	  , SAPTradingPartner
	  , SAPTransactionType
	  , SAPAmount
	  , SAPAmountInLocalCurrency
	  , SAPAmountInSecondLocalCurrency
	  , SAPAmountInThirdLocalCurrency
	  , SAPAssignmentNumber
	  , SAPItemText
	  , SAPTaxCode
	  , SAPRICode
	  , SAPUnderwritingYear
	  , SAPAccidentYear
	  , SAPRiskLocation
	  , SAPCATCode
	  , SAPASLOB
	  , SAPMovementType
	  , SAPCYPY
	  , SAPRLOB
	  , SAPChannel
	  , SAPCountryGLAccount
	  , SAPCodeBlock1
	  , fecha_lectura
	  , fecha_cargue_fuente
	  , periodo_contable
	)
	SELECT 'COLSobrecomisiones'                                  -- SAPExtractName
		 , ex.extractid                                          -- ExtractID
		 , CAST(row_number() OVER (PARTITION BY b.periodo_contable, ex.extractid
							  ORDER BY
                                  coalesce(hg1.mapped_sapglaccount, hg2.mapped_sapglaccount, hg3.mapped_sapglaccount),
                                  ht.mapped_saptransactioncode,
                                  hl.mapped_sapledger,
                                  b.moneda,
                                  hs.mapped_sapbusinessarea,
                                  coalesce(pc1.mapped_sapprofitcenter, pc2.mapped_sapprofitcenter, pc3.mapped_sapprofitcenter,
                                           pc4.mapped_sapprofitcenter, pc5.mapped_sapprofitcenter, pc6.mapped_sapprofitcenter,
                                           pc7.mapped_sapprofitcenter, pc8.mapped_sapprofitcenter, pc9.mapped_sapprofitcenter),
                                  coalesce(hcc1.mapped_sapcostcenter, hcc2.mapped_sapcostcenter),
                                  coalesce(htp1.mapped_saptradingpartner, htp2.mapped_saptradingpartner, ''),
                                  coalesce(hrc1.mapped_sapricode, hrc2.mapped_sapricode, ''),
                                  hch.mapped_sapchannel,
                                  coalesce(hgc1.mapped_sapcountryglaccount, hgc2.mapped_sapcountryglaccount,
                                           hgc3.mapped_sapcountryglaccount, hgc4.mapped_sapcountryglaccount),
                                  hcb.mapped_sapcodeblock1
                              ) - 1 AS VARCHAR(64))     -- SAPSequence
		 , 0                                                     -- SAPRecordCount
		 , ht.mapped_saptransactioncode                          -- SAPTransactionCode
		 , hl.mapped_sapledger                                   -- SAPLedger
		 , hc.mapped_sapcompanycode                              -- SAPCompanyCode
		 , CAST(b.SAPDocumentDate AS VARCHAR(64))
		 , CAST(b.SAPPostingDate AS VARCHAR(64))
		 , ''                                                    -- SAPExchangeRate
		 , 'YI'                                                  -- SAPDocumentType
		 , ex.extractid                                          -- SAPReference
		 , b.moneda                                              -- SAPCurrencyKey
		 , 'COLSobrecomisiones'                                  -- SAPDocumentHeaderText
		 , ''                                                    -- SAPReversalReason
		 , ''                                                    -- SAPReversalDate
		 , coalesce(hg1.mapped_sapglaccount, hg2.mapped_sapglaccount, hg3.mapped_sapglaccount)
		 , hs.mapped_sapbusinessarea
		 , coalesce(pc1.mapped_sapprofitcenter, pc2.mapped_sapprofitcenter, pc3.mapped_sapprofitcenter
				  , pc4.mapped_sapprofitcenter, pc5.mapped_sapprofitcenter, pc6.mapped_sapprofitcenter
				  , pc7.mapped_sapprofitcenter, pc8.mapped_sapprofitcenter, pc9.mapped_sapprofitcenter)
		 , coalesce(hcc1.mapped_sapcostcenter, hcc2.mapped_sapcostcenter)
		 , coalesce(htp1.mapped_saptradingpartner, htp2.mapped_saptradingpartner, '')
		 , ''                                                    -- SAPTransactionType
		 , CAST(sum(cast(b.valor_apunte_absoluto AS numeric(18,0))) AS VARCHAR(64))   -- SAPAmount
		 , ''                                                    -- SAPAmountInLocalCurrency
		 , ''                                                    -- SAPAmountInSecondLocalCurrency
		 , ''                                                    -- SAPAmountInThirdLocalCurrency
		 , '-1'                                                  -- SAPAssignmentNumber
		 , ''                                                    -- SAPItemText
		 , ''                                                    -- SAPTaxCode
		 , coalesce(hrc1.mapped_sapricode, hrc2.mapped_sapricode, '')
		 , ''                                                    -- SAPUnderwritingYear
		 , ''                                                    -- SAPAccidentYear
		 , ''                                                    -- SAPRiskLocation
		 , ''                                                    -- SAPCATCode
		 , ''                                                    -- SAPASLOB
		 , ''                                                    -- SAPMovementType
		 , ''                                                    -- SAPCYPY
		 , ''                                                    -- SAPRLOB
		 , hch.mapped_sapchannel
		 , coalesce(hgc1.mapped_sapcountryglaccount, hgc2.mapped_sapcountryglaccount
				  , hgc3.mapped_sapcountryglaccount, hgc4.mapped_sapcountryglaccount)
		 , coalesce(hcb.mapped_sapcodeblock1, '')
		 , TIMEZONE('America/Bogota', CAST(GETDATE() AS TIMESTAMPTZ)) AS fecha_lectura --Fecha y hora de ingesta
		 , to_char(b.fecha_ejecucion_dwh, 'YYYYMMDD_HH24MISS')   -- fecha_cargue_fuente
		 , CAST(b.periodo_contable AS INTEGER)
	FROM (
		SELECT b.*
			 , b.sucursal_contable     AS sucursal_prod
			 , b.ramo_producto_tecnico AS ramo_prod
			 , to_char(getdate(), 'YYYYMMDD')::int AS SAPDocumentDate
			 , CASE
				   WHEN to_char(getdate(), 'YYYYMM')::int = cast(b.periodo_contable AS integer)
					   THEN to_char(getdate(), 'YYYYMMDD')::int
				   ELSE to_char(dateadd(day, -1 * cast(extract(day FROM getdate()) AS integer), getdate())
							   , 'YYYYMMDD')::int
			   END AS SAPPostingDate
		FROM middleware.dwh_sobrecomisiones_h b
		WHERE b.periodo_contable = p_periodo
		  AND to_char(b.fecha_ejecucion_dwh, 'YYYYMMDD_HH24MISS') = p_fecha_cargue_fuente
	) b
	LEFT JOIN ipa.homologa_ledger hl
		   ON b.libro = hl.libro
	LEFT JOIN ipa.homologa_transaction_code ht
		   ON hl.mapped_sapledger = ht.sapledger
	LEFT JOIN ipa.homologa_company hc
		   ON b.compania = hc.compania
	LEFT JOIN (SELECT * FROM ipa.homologa_coa_gl_account WHERE opcion = 1) hg1
		   ON b.compania = hg1.compania
		  AND b.cuenta_local = hg1.cuenta_local
		  AND b.subcuenta_local = hg1.subcuenta_local
		  AND b.tipo_movimiento_poliza = hg1.tipo_movimiento_poliza
	LEFT JOIN (SELECT * FROM ipa.homologa_coa_gl_account WHERE opcion = 2) hg2
		   ON b.compania = hg2.compania
		  AND b.cuenta_local = hg2.cuenta_local
		  AND b.subcuenta_local = hg2.subcuenta_local
	LEFT JOIN (SELECT * FROM ipa.homologa_coa_gl_account WHERE opcion = 3) hg3
		   ON b.compania = hg3.compania
		  AND b.cuenta_local = hg3.cuenta_local
		  AND b.subcuenta_local = hg3.subcuenta_local
	LEFT JOIN (SELECT * FROM ipa.homologa_coa_country_gl_account WHERE opcion = 1) hgc1
		   ON b.compania = hgc1.compania
		  AND b.cuenta_local = hgc1.cuenta_local
		  AND b.subcuenta_local = hgc1.subcuenta_local
	LEFT JOIN (SELECT * FROM ipa.homologa_coa_country_gl_account WHERE opcion = 2) hgc2
		   ON b.compania = hgc2.compania
		  AND b.cuenta_local = hgc2.cuenta_local
	LEFT JOIN (SELECT * FROM ipa.homologa_coa_country_gl_account WHERE opcion = 31) hgc3
		   ON b.cuenta_local = hgc3.cuenta_local
		  AND b.subcuenta_local = hgc3.subcuenta_local
	LEFT JOIN (SELECT * FROM ipa.homologa_coa_country_gl_account WHERE opcion = 31) hgc4
		   ON b.cuenta_local = hgc4.cuenta_local
	LEFT JOIN ipa.homologa_business_area hs
		   ON b.sucursal_contable = hs.sucursal_contable
	LEFT JOIN (SELECT * FROM amocom.homologa_profit_center WHERE opcion = 1) pc1
		   ON b.ramo_contable = pc1.ramo_contable
		  AND b.ramo_prod = pc1.ramo_producto_tecnico
		  AND b.sucursal_prod = pc1.sucursal_contable
		  AND b.modalidad = pc1.modalidad
	LEFT JOIN (SELECT * FROM amocom.homologa_profit_center WHERE opcion = 2) pc2
		   ON b.ramo_contable = pc2.ramo_contable
		  AND b.ramo_prod = pc2.ramo_producto_tecnico
		  AND b.sucursal_prod = pc2.sucursal_contable
	LEFT JOIN (SELECT * FROM amocom.homologa_profit_center WHERE opcion = 3) pc3
		   ON b.ramo_contable = pc3.ramo_contable
		  AND b.ramo_prod = pc3.ramo_producto_tecnico
		  AND b.modalidad = pc3.modalidad
	LEFT JOIN (SELECT * FROM amocom.homologa_profit_center WHERE opcion = 4) pc4
		   ON b.ramo_contable = pc4.ramo_contable
		  AND b.sucursal_prod = pc4.sucursal_contable
		  AND b.modalidad = pc4.modalidad
	LEFT JOIN (SELECT * FROM amocom.homologa_profit_center WHERE opcion = 5) pc5
		   ON b.ramo_contable = pc5.ramo_contable
		  AND b.modalidad = pc5.modalidad
	LEFT JOIN (SELECT * FROM amocom.homologa_profit_center WHERE opcion = 6) pc6
		   ON b.ramo_contable = pc6.ramo_contable
		  AND b.sucursal_prod = pc6.sucursal_contable
	LEFT JOIN (SELECT * FROM amocom.homologa_profit_center WHERE opcion = 7) pc7
		   ON b.ramo_contable = pc7.ramo_contable
		  AND b.ramo_prod = pc7.ramo_producto_tecnico
	LEFT JOIN (SELECT * FROM amocom.homologa_profit_center WHERE opcion = 8) pc8
		   ON b.ramo_contable = pc8.ramo_contable
	CROSS JOIN (SELECT * FROM amocom.homologa_profit_center WHERE opcion = 9) pc9
	LEFT JOIN (SELECT * FROM ipa.homologa_cost_center WHERE opcion = 1) hcc1
		   ON b.unidad_negocio = hcc1.unidad_negocios
	LEFT JOIN (SELECT * FROM ipa.homologa_cost_center WHERE opcion = 2) hcc2
		   ON hc.mapped_sapcompanycode = hcc2.sapcompanycode
	LEFT JOIN (SELECT * FROM ipa.homologa_trading_partner WHERE opcion = 1) htp1
		   ON b.cuenta_local = htp1.cuenta_local
		  AND b.subcuenta_local = htp1.subcuenta_local
	LEFT JOIN (SELECT * FROM ipa.homologa_trading_partner WHERE opcion = 2) htp2
		   ON b.cuenta_local = htp2.cuenta_local
	LEFT JOIN (SELECT * FROM ipa.homologa_ri_code WHERE opcion = 1) hrc1
		   ON b.cuenta_local = hrc1.cuenta_local
		  AND b.subcuenta_local = hrc1.subcuenta_local
	LEFT JOIN (SELECT * FROM ipa.homologa_ri_code WHERE opcion = 2) hrc2
		   ON b.cuenta_local = hrc2.cuenta_local
	LEFT JOIN ipa.homologa_channel hch
		   ON b.sucursal_contable = hch.sucursal_contable
	LEFT JOIN ipa.homologa_code_block_1 hcb
		   ON b.cuenta_local = hcb.cuenta_local
		  AND b.subcuenta_local = hcb.subcuenta_local
	JOIN ipa.secuencia_extract_id ex
	  ON ex.interfaz = 'COLSOBRECOMISIONES'
	 AND ex.periodo_contable = p_periodo
	 AND ex.fecha_cargue_fuente = p_fecha_cargue_fuente
	 AND ex.sapcompanycode = hc.mapped_sapcompanycode
	GROUP BY ex.extractid
		   , ht.mapped_saptransactioncode
		   , hl.mapped_sapledger
		   , hc.mapped_sapcompanycode
		   , b.SAPDocumentDate
		   , b.SAPPostingDate
		   , b.moneda
		   , coalesce(hg1.mapped_sapglaccount, hg2.mapped_sapglaccount, hg3.mapped_sapglaccount)
		   , hs.mapped_sapbusinessarea
		   , coalesce(pc1.mapped_sapprofitcenter, pc2.mapped_sapprofitcenter, pc3.mapped_sapprofitcenter
					, pc4.mapped_sapprofitcenter, pc5.mapped_sapprofitcenter, pc6.mapped_sapprofitcenter
					, pc7.mapped_sapprofitcenter, pc8.mapped_sapprofitcenter, pc9.mapped_sapprofitcenter)
		   , coalesce(hcc1.mapped_sapcostcenter, hcc2.mapped_sapcostcenter)
		   , coalesce(htp1.mapped_saptradingpartner, htp2.mapped_saptradingpartner, '')
		   , coalesce(hrc1.mapped_sapricode, hrc2.mapped_sapricode, '')
		   , hch.mapped_sapchannel
		   , coalesce(hgc1.mapped_sapcountryglaccount, hgc2.mapped_sapcountryglaccount
					, hgc3.mapped_sapcountryglaccount, hgc4.mapped_sapcountryglaccount)
		   , hcb.mapped_sapcodeblock1
		   , b.periodo_contable
		   , to_char(b.fecha_ejecucion_dwh, 'YYYYMMDD_HH24MISS')
	HAVING sum(cast(b.valor_apunte_absoluto AS numeric(18,0))) <> 0;

/*-----------------------------------------------------------------------------
  2.1 Abortar el proceso si hay GLAccount vacío
-----------------------------------------------------------------------------*/
	SELECT count(*) INTO v_cnt
	FROM ipa.dwh_dia
	WHERE sapglaccount IS NULL;

    IF v_cnt > 0 THEN
        -- Identificar las combinaciones de origen que no encuentran GLAccount
        -- usando las mismas opciones 1/2/3 de homologacion del cargue.
        -- Limitar a las companias SAP que realmente tienen filas nulas en DWH_DIA.
        SELECT COALESCE(LISTAGG(
                   'Cia local=' || COALESCE(CAST(compania_local AS VARCHAR(32)), '(nulo)')
                   || '; Cia SAP=' || COALESCE(CAST(compania_sap AS VARCHAR(32)), '(nulo)')
                   || '; Cuenta=' || COALESCE(CAST(cuenta_local AS VARCHAR(32)), '(nulo)')
                   || '; Subcuenta=' || COALESCE(CAST(subcuenta_local AS VARCHAR(32)), '(nulo)')
                   || '; Tipo mov=' || COALESCE(CAST(tipo_movimiento_poliza AS VARCHAR(32)), '(nulo)')
                   || '; Moneda=' || COALESCE(CAST(moneda AS VARCHAR(16)), '(nulo)')
                   || '; Reg fuente=' || CAST(registros_fuente AS VARCHAR(32))
                   || '; Valor fuente=' || COALESCE(CAST(valor_fuente AS VARCHAR(64)), '(nulo)'),
                   ' | '
               ) WITHIN GROUP (ORDER BY rn), '(sin combinaciones fuente identificadas)'),
               COALESCE(MAX(total_grupos), 0)
        INTO v_detalle, v_total_detalle
        FROM (
            SELECT c.*,
                   COUNT(*) OVER () AS total_grupos,
                   ROW_NUMBER() OVER (
                       ORDER BY compania_sap, compania_local, cuenta_local,
                                subcuenta_local, tipo_movimiento_poliza, moneda
                   ) AS rn
            FROM (
                    SELECT b.compania AS compania_local,
                           hc.mapped_sapcompanycode AS compania_sap,
                           b.cuenta_local AS cuenta_local,
                           b.subcuenta_local AS subcuenta_local,
                           b.tipo_movimiento_poliza AS tipo_movimiento_poliza,
                           b.moneda AS moneda,
                           COUNT(*) AS registros_fuente,
                           SUM(CAST(b.valor_apunte_absoluto AS NUMERIC(18,0))) AS valor_fuente
                    FROM middleware.dwh_sobrecomisiones_h b
                    JOIN ipa.homologa_company hc
                        ON b.compania = hc.compania
                    LEFT JOIN ipa.homologa_coa_gl_account hg1
                        ON b.compania = hg1.compania
                        AND b.cuenta_local = hg1.cuenta_local
                        AND b.subcuenta_local = hg1.subcuenta_local
                        AND b.tipo_movimiento_poliza = hg1.tipo_movimiento_poliza
                        AND hg1.opcion = 1
                    LEFT JOIN ipa.homologa_coa_gl_account hg2
                        ON b.compania = hg2.compania
                        AND b.cuenta_local = hg2.cuenta_local
                        AND b.subcuenta_local = hg2.subcuenta_local
                        AND hg2.opcion = 2
                    LEFT JOIN ipa.homologa_coa_gl_account hg3
                        ON b.compania = hg3.compania
                        AND b.cuenta_local = hg3.cuenta_local
                        AND hg3.opcion = 3
                    WHERE b.periodo_contable = p_periodo
                      AND to_char(b.fecha_ejecucion_dwh, 'YYYYMMDD_HH24MISS') = p_fecha_cargue_fuente
                      AND COALESCE(hg1.mapped_sapglaccount, hg2.mapped_sapglaccount, hg3.mapped_sapglaccount) IS NULL
                      AND EXISTS (
                          SELECT 1
                          FROM ipa.dwh_dia d
                          WHERE d.sapglaccount IS NULL
                            AND d.sapcompanycode = hc.mapped_sapcompanycode
                      )
                    GROUP BY b.compania, hc.mapped_sapcompanycode, b.cuenta_local, b.subcuenta_local, b.tipo_movimiento_poliza, b.moneda
                ) c
        ) numerados
        WHERE rn <= 10;

        RAISE EXCEPTION 'ERROR IPA SOBRECOMISIONES - GLAccount vacio. Periodo %, fecha fuente %, filas DWH sin cuenta SAP %, grupos candidatos fuente % (max. 10): %',
            p_periodo, p_fecha_cargue_fuente, v_cnt, v_total_detalle, v_detalle;
    END IF;

/*-----------------------------------------------------------------------------
  2.2 Abortar el proceso si hay faltantes en HOMOLOGA_CAMPOS_POR_CUENTA
-----------------------------------------------------------------------------*/
	SELECT count(*) INTO v_cnt
	FROM (
		SELECT DISTINCT a.sapglaccount, a.sapcompanycode
		FROM ipa.dwh_dia a
		LEFT JOIN ipa.homologa_campos_por_cuenta cc
			   ON a.sapglaccount = cc.sapglaccount
			  AND a.sapcompanycode = cc.sapcompanycode
		WHERE cc.sapglaccount IS NULL
	) x;

    IF v_cnt > 0 THEN
        -- Mostrar las mismas combinaciones SAP/compania del control original,
        -- enriquecidas con cantidad de filas e importe de DWH_DIA.
        SELECT COALESCE(LISTAGG(
                   'GLAccount=' || COALESCE(CAST(sapglaccount AS VARCHAR(32)), '(nulo)')
                   || '; Cia SAP=' || COALESCE(CAST(sapcompanycode AS VARCHAR(32)), '(nulo)')
                   || '; Reg DWH=' || CAST(registros AS VARCHAR(32))
                   || '; Valor=' || COALESCE(CAST(valor AS VARCHAR(64)), '(nulo)'),
                   ' | '
               ) WITHIN GROUP (ORDER BY rn), '(sin detalle)')
        INTO v_detalle
        FROM (
            SELECT f.*,
                   ROW_NUMBER() OVER (ORDER BY sapcompanycode, sapglaccount) AS rn
            FROM (
                    SELECT a.sapglaccount, a.sapcompanycode,
                           COUNT(*) AS registros,
                           SUM(CAST(a.sapamount AS NUMERIC(18,0))) AS valor
                    FROM ipa.dwh_dia a
                    LEFT JOIN ipa.homologa_campos_por_cuenta cc
                        ON a.sapglaccount = cc.sapglaccount
                       AND a.sapcompanycode = cc.sapcompanycode
                    WHERE cc.sapglaccount IS NULL
                    GROUP BY a.sapglaccount, a.sapcompanycode
                ) f
        ) numerados
        WHERE rn <= 10;

        RAISE EXCEPTION 'ERROR IPA SOBRECOMISIONES - Homologa Campos por Cuenta. Periodo %, fecha fuente %, combinaciones sin homologar % (max. 10): %',
            p_periodo, p_fecha_cargue_fuente, v_cnt, v_detalle;
    END IF;

/*-----------------------------------------------------------------------------
  2.3 Abortar el proceso si la interfaz no está balanceada
-----------------------------------------------------------------------------*/
	SELECT sum(cast(sapamount AS numeric(18,0))) INTO v_suma
	FROM ipa.dwh_dia;

    IF v_suma <> 0 THEN
        -- Conservar la suma GLOBAL como condicion. Los saldos individuales no son
        -- errores por si mismos: solo se muestran para facilitar el diagnostico.
        SELECT COALESCE(LISTAGG(
                   'GLAccount=' || COALESCE(CAST(sapglaccount AS VARCHAR(32)), '(nulo)')
                   || '; Reg DWH=' || CAST(registros AS VARCHAR(32))
                   || '; Saldo=' || COALESCE(CAST(saldo AS VARCHAR(64)), '(nulo)'),
                   ' | '
               ) WITHIN GROUP (ORDER BY rn), '(sin detalle)'),
               COALESCE(MAX(total_grupos), 0)
        INTO v_detalle, v_total_detalle
        FROM (
            SELECT s.*,
                   COUNT(*) OVER () AS total_grupos,
                   ROW_NUMBER() OVER (
                       ORDER BY ABS(saldo) DESC NULLS LAST, sapglaccount
                   ) AS rn
            FROM (
                    SELECT sapglaccount,
                           COUNT(*) AS registros,
                           SUM(CAST(sapamount AS NUMERIC(18,0))) AS saldo
                    FROM ipa.dwh_dia
                    GROUP BY sapglaccount
                ) s
        ) numerados
        WHERE rn <= 10;

        RAISE EXCEPTION 'ERROR IPA SOBRECOMISIONES - Interfaz no balanceada. Periodo %, fecha fuente %, suma SAPAmount %, cuentas % (max. 10 mayores saldos absolutos): %',
            p_periodo, p_fecha_cargue_fuente, v_suma, v_total_detalle, v_detalle;
    END IF;

/*-----------------------------------------------------------------------------
  3. Trae valores por defecto
-----------------------------------------------------------------------------*/
	TRUNCATE TABLE ipa.dwh_sobrecomisiones_dia;

	INSERT INTO ipa.dwh_sobrecomisiones_dia (
		SAPExtractName
	  , ExtractID
	  , SAPSequence
	  , SAPRecordCount
	  , SAPTransactionCode
	  , SAPLedger
	  , SAPCompanyCode
	  , SAPDocumentDate
	  , SAPPostingDate
	  , SAPExchangeRate
	  , SAPDocumentType
	  , SAPReference
	  , SAPCurrencyKey
	  , SAPDocumentHeaderText
	  , SAPReversalReason
	  , SAPReversalDate
	  , SAPGLAccount
	  , SAPBusinessArea
	  , SAPProfitCenter
	  , SAPCostCenter
	  , SAPTradingPartner
	  , SAPTransactionType
	  , SAPAmount
	  , SAPAmountInLocalCurrency
	  , SAPAmountInSecondLocalCurrency
	  , SAPAmountInThirdLocalCurrency
	  , SAPAssignmentNumber
	  , SAPItemText
	  , SAPTaxCode
	  , SAPRICode
	  , SAPUnderwritingYear
	  , SAPAccidentYear
	  , SAPRiskLocation
	  , SAPCATCode
	  , SAPASLOB
	  , SAPMovementType
	  , SAPCYPY
	  , SAPRLOB
	  , SAPChannel
	  , SAPCountryGLAccount
	  , SAPCodeBlock1
	  , fecha_lectura
	  , fecha_cargue_fuente
	  , periodo_contable
	)
	SELECT a.sapextractname
		 , a.extractid
		 , a.sapsequence
		 , CAST((SELECT count(1)
			FROM ipa.dwh_dia b
			WHERE a.fecha_cargue_fuente = b.fecha_cargue_fuente
			  AND a.extractid = b.extractid) AS INTEGER)                      -- SAPRecordCount
		 , a.saptransactioncode
		 , a.sapledger
		 , a.sapcompanycode
		 , a.sapdocumentdate
		 , a.sappostingdate
		 , a.sapexchangerate
		 , a.sapdocumenttype
		 , a.sapreference
		 , a.sapcurrencykey
		 , a.sapdocumentheadertext
		 , a.sapreversalreason
		 , a.sapreversaldate
		 , a.sapglaccount
		 , CASE
			   WHEN coalesce(cc.sapbusinessarea, '-') = '' THEN ''
			   WHEN coalesce(cc.sapbusinessarea, '-') IN ('O', 'R')
					AND coalesce(a.sapbusinessarea, '') = '' THEN vd.sapbusinessarea
			   ELSE a.sapbusinessarea
		   END
		 , CASE
			   WHEN coalesce(cc.sapprofitcenter, '-') = '' THEN ''
			   WHEN coalesce(cc.sapprofitcenter, '-') IN ('O', 'R')
					AND coalesce(a.sapprofitcenter, '') = '' THEN vd.sapprofitcenter
			   ELSE a.sapprofitcenter
		   END
		 , CASE
			   WHEN coalesce(cc.sapcostcenter, '-') = '' THEN ''
			   WHEN coalesce(cc.sapcostcenter, '-') IN ('O', 'R')
					AND coalesce(a.sapcostcenter, '') = '' THEN vd.sapcostcenter
			   ELSE a.sapcostcenter
		   END
		 , CASE
			   WHEN coalesce(cc.saptradingpartner, '-') = '' THEN ''
			   WHEN coalesce(cc.saptradingpartner, '-') IN ('O', 'R')
					AND coalesce(a.saptradingpartner, '') = '' THEN vd.saptradingpartner
			   ELSE a.saptradingpartner
		   END
		 , CASE
			   WHEN coalesce(cc.saptransactiontype, '-') = '' THEN ''
			   WHEN coalesce(cc.saptransactiontype, '-') IN ('O', 'R')
					AND coalesce(a.saptransactiontype, '') = '' THEN vd.saptransactiontype
			   ELSE a.saptransactiontype
		   END
		 , a.sapamount
		 , a.sapamountinlocalcurrency
		 , a.sapamountinsecondlocalcurrency
		 , a.sapamountinthirdlocalcurrency
		 , CASE
			   WHEN coalesce(cc.sapassignmentnumber, '-') = '' THEN ''
			   WHEN coalesce(cc.sapassignmentnumber, '-') IN ('O', 'R')
					AND coalesce(a.sapassignmentnumber, '') = '' THEN vd.sapassignmentnumber
			   ELSE a.sapassignmentnumber
		   END
		 , a.sapitemtext
		 , a.saptaxcode
		 , CASE
			   WHEN coalesce(cc.sapricode, '-') = '' THEN ''
			   WHEN coalesce(cc.sapricode, '-') IN ('O', 'R')
					AND coalesce(a.sapricode, '') = '' THEN vd.sapricode
			   ELSE a.sapricode
		   END
		 , CASE
			   WHEN coalesce(cc.sapunderwritingyear, '-') = '' THEN ''
			   WHEN coalesce(cc.sapunderwritingyear, '-') IN ('O', 'R')
					AND coalesce(a.sapunderwritingyear, '') = '' THEN vd.sapunderwritingyear
			   ELSE a.sapunderwritingyear
		   END
		 , CASE
			   WHEN coalesce(cc.sapaccidentyear, '-') = '' THEN ''
			   WHEN coalesce(cc.sapaccidentyear, '-') IN ('O', 'R')
					AND coalesce(a.sapaccidentyear, '') = '' THEN vd.sapaccidentyear
			   ELSE a.sapaccidentyear
		   END
		 , CASE
			   WHEN coalesce(cc.saprisklocation, '-') = '' THEN ''
			   WHEN coalesce(cc.saprisklocation, '-') IN ('O', 'R')
					AND coalesce(a.saprisklocation, '') = '' THEN vd.saprisklocation
			   ELSE a.saprisklocation
		   END
		 , CASE
			   WHEN coalesce(cc.sapcatcode, '-') = '' THEN ''
			   WHEN coalesce(cc.sapcatcode, '-') IN ('O', 'R')
					AND coalesce(a.sapcatcode, '') = '' THEN vd.sapcatcode
			   ELSE a.sapcatcode
		   END
		 , CASE
			   WHEN coalesce(cc.sapaslob, '-') = '' THEN ''
			   WHEN coalesce(cc.sapaslob, '-') IN ('O', 'R')
					AND coalesce(a.sapaslob, '') = '' THEN vd.sapaslob
			   ELSE a.sapaslob
		   END
		 , CASE
			   WHEN coalesce(cc.sapmovementtype, '-') = '' THEN ''
			   WHEN coalesce(cc.sapmovementtype, '-') IN ('O', 'R')
					AND coalesce(a.sapmovementtype, '') = '' THEN vd.sapmovementtype
			   ELSE a.sapmovementtype
		   END
		 , CASE
			   WHEN coalesce(cc.sapcypy, '-') = '' THEN ''
			   WHEN coalesce(cc.sapcypy, '-') IN ('O', 'R')
					AND coalesce(a.sapcypy, '') = '' THEN vd.sapcypy
			   ELSE a.sapcypy
		   END
		 , CASE
			   WHEN coalesce(cc.saprlob, '-') = '' THEN ''
			   WHEN coalesce(cc.saprlob, '-') IN ('O', 'R')
					AND coalesce(a.saprlob, '') = '' THEN vd.saprlob
			   ELSE a.saprlob
		   END
		 , CASE
			   WHEN coalesce(cc.sapchannel, '-') = '' THEN ''
			   WHEN coalesce(cc.sapchannel, '-') IN ('O', 'R')
					AND coalesce(a.sapchannel, '') = '' THEN vd.sapchannel
			   ELSE a.sapchannel
		   END
		 , CASE
			   WHEN coalesce(cc.sapcountryglaccount, '-') = '' THEN ''
			   WHEN coalesce(cc.sapcountryglaccount, '-') IN ('O', 'R')
					AND coalesce(a.sapcountryglaccount, '') = '' THEN vd.sapcountryglaccount
			   ELSE a.sapcountryglaccount
		   END
		 , CASE
			   WHEN coalesce(cc.sapcodeblock1, '-') = '' THEN ''
			   WHEN coalesce(cc.sapcodeblock1, '-') IN ('O', 'R')
					AND coalesce(a.sapcodeblock1, '') = '' THEN vd.sapcodeblock1
			   ELSE a.sapcodeblock1
		   END
		 , a.fecha_lectura
		 , a.fecha_cargue_fuente
		 , a.periodo_contable
	FROM ipa.dwh_dia a
	JOIN ipa.homologa_campos_por_cuenta cc
	  ON a.sapglaccount = cc.sapglaccount
	 AND a.sapcompanycode = cc.sapcompanycode
	JOIN ipa.homologa_valores_default vd
	  ON vd.sapextractname = 'COLGenerica';

/*-----------------------------------------------------------------------------
  2.1 (repetido en el original) Abortar si hay GLAccount vacío
-----------------------------------------------------------------------------*/
	SELECT count(*) INTO v_cnt
	FROM ipa.dwh_dia
	WHERE sapglaccount IS NULL;

    IF v_cnt > 0 THEN
        -- Identificar las combinaciones de origen que no encuentran GLAccount
        -- usando las mismas opciones 1/2/3 de homologacion del cargue.
        -- Limitar a las companias SAP que realmente tienen filas nulas en DWH_DIA.
        SELECT COALESCE(LISTAGG(
                   'Cia local=' || COALESCE(CAST(compania_local AS VARCHAR(32)), '(nulo)')
                   || '; Cia SAP=' || COALESCE(CAST(compania_sap AS VARCHAR(32)), '(nulo)')
                   || '; Cuenta=' || COALESCE(CAST(cuenta_local AS VARCHAR(32)), '(nulo)')
                   || '; Subcuenta=' || COALESCE(CAST(subcuenta_local AS VARCHAR(32)), '(nulo)')
                   || '; Tipo mov=' || COALESCE(CAST(tipo_movimiento_poliza AS VARCHAR(32)), '(nulo)')
                   || '; Moneda=' || COALESCE(CAST(moneda AS VARCHAR(16)), '(nulo)')
                   || '; Reg fuente=' || CAST(registros_fuente AS VARCHAR(32))
                   || '; Valor fuente=' || COALESCE(CAST(valor_fuente AS VARCHAR(64)), '(nulo)'),
                   ' | '
               ) WITHIN GROUP (ORDER BY rn), '(sin combinaciones fuente identificadas)'),
               COALESCE(MAX(total_grupos), 0)
        INTO v_detalle, v_total_detalle
        FROM (
            SELECT c.*,
                   COUNT(*) OVER () AS total_grupos,
                   ROW_NUMBER() OVER (
                       ORDER BY compania_sap, compania_local, cuenta_local,
                                subcuenta_local, tipo_movimiento_poliza, moneda
                   ) AS rn
            FROM (
                    SELECT b.compania AS compania_local,
                           hc.mapped_sapcompanycode AS compania_sap,
                           b.cuenta_local AS cuenta_local,
                           b.subcuenta_local AS subcuenta_local,
                           b.tipo_movimiento_poliza AS tipo_movimiento_poliza,
                           b.moneda AS moneda,
                           COUNT(*) AS registros_fuente,
                           SUM(CAST(b.valor_apunte_absoluto AS NUMERIC(18,0))) AS valor_fuente
                    FROM middleware.dwh_sobrecomisiones_h b
                    JOIN ipa.homologa_company hc
                        ON b.compania = hc.compania
                    LEFT JOIN ipa.homologa_coa_gl_account hg1
                        ON b.compania = hg1.compania
                        AND b.cuenta_local = hg1.cuenta_local
                        AND b.subcuenta_local = hg1.subcuenta_local
                        AND b.tipo_movimiento_poliza = hg1.tipo_movimiento_poliza
                        AND hg1.opcion = 1
                    LEFT JOIN ipa.homologa_coa_gl_account hg2
                        ON b.compania = hg2.compania
                        AND b.cuenta_local = hg2.cuenta_local
                        AND b.subcuenta_local = hg2.subcuenta_local
                        AND hg2.opcion = 2
                    LEFT JOIN ipa.homologa_coa_gl_account hg3
                        ON b.compania = hg3.compania
                        AND b.cuenta_local = hg3.cuenta_local
                        AND hg3.opcion = 3
                    WHERE b.periodo_contable = p_periodo
                      AND to_char(b.fecha_ejecucion_dwh, 'YYYYMMDD_HH24MISS') = p_fecha_cargue_fuente
                      AND COALESCE(hg1.mapped_sapglaccount, hg2.mapped_sapglaccount, hg3.mapped_sapglaccount) IS NULL
                      AND EXISTS (
                          SELECT 1
                          FROM ipa.dwh_dia d
                          WHERE d.sapglaccount IS NULL
                            AND d.sapcompanycode = hc.mapped_sapcompanycode
                      )
                    GROUP BY b.compania, hc.mapped_sapcompanycode, b.cuenta_local, b.subcuenta_local, b.tipo_movimiento_poliza, b.moneda
                ) c
        ) numerados
        WHERE rn <= 10;

        RAISE EXCEPTION 'ERROR IPA SOBRECOMISIONES - Hay SAPGLAccount vacios (control posterior a valores por defecto). Periodo %, fecha fuente %, filas DWH sin cuenta SAP %, grupos candidatos fuente % (max. 10): %',
            p_periodo, p_fecha_cargue_fuente, v_cnt, v_total_detalle, v_detalle;
    END IF;

/*-----------------------------------------------------------------------------
  3. Registro datos históricos
-----------------------------------------------------------------------------*/
	INSERT INTO ipa.dwh_sobrecomisiones_h (
		SAPExtractName
	  , ExtractID
	  , SAPSequence
	  , SAPRecordCount
	  , SAPTransactionCode
	  , SAPLedger
	  , SAPCompanyCode
	  , SAPDocumentDate
	  , SAPPostingDate
	  , SAPExchangeRate
	  , SAPDocumentType
	  , SAPReference
	  , SAPCurrencyKey
	  , SAPDocumentHeaderText
	  , SAPReversalReason
	  , SAPReversalDate
	  , SAPGLAccount
	  , SAPBusinessArea
	  , SAPProfitCenter
	  , SAPCostCenter
	  , SAPTradingPartner
	  , SAPTransactionType
	  , SAPAmount
	  , SAPAmountInLocalCurrency
	  , SAPAmountInSecondLocalCurrency
	  , SAPAmountInThirdLocalCurrency
	  , SAPAssignmentNumber
	  , SAPItemText
	  , SAPTaxCode
	  , SAPRICode
	  , SAPUnderwritingYear
	  , SAPAccidentYear
	  , SAPRiskLocation
	  , SAPCATCode
	  , SAPASLOB
	  , SAPMovementType
	  , SAPCYPY
	  , SAPRLOB
	  , SAPChannel
	  , SAPCountryGLAccount
	  , SAPCodeBlock1
	  , fecha_lectura
	  , fecha_cargue_fuente
	  , periodo_contable
	)
	SELECT sapextractname
		 , extractid
		 , sapsequence
		 , saprecordcount
		 , saptransactioncode
		 , sapledger
		 , sapcompanycode
		 , sapdocumentdate
		 , sappostingdate
		 , sapexchangerate
		 , sapdocumenttype
		 , sapreference
		 , sapcurrencykey
		 , sapdocumentheadertext
		 , sapreversalreason
		 , sapreversaldate
		 , sapglaccount
		 , sapbusinessarea
		 , sapprofitcenter
		 , sapcostcenter
		 , saptradingpartner
		 , saptransactiontype
		 , sapamount
		 , sapamountinlocalcurrency
		 , sapamountinsecondlocalcurrency
		 , sapamountinthirdlocalcurrency
		 , sapassignmentnumber
		 , sapitemtext
		 , saptaxcode
		 , sapricode
		 , sapunderwritingyear
		 , sapaccidentyear
		 , saprisklocation
		 , sapcatcode
		 , sapaslob
		 , sapmovementtype
		 , sapcypy
		 , saprlob
		 , sapchannel
		 , sapcountryglaccount
		 , sapcodeblock1
		 , fecha_lectura
		 , fecha_cargue_fuente
		 , periodo_contable
	FROM ipa.dwh_sobrecomisiones_dia;

/*-----------------------------------------------------------------------------
  5. Llamar procedimiento de validación
	 OJO: es una llamada anidada. Si ipa.pro_sobrecomisiones_valida hace
	 TRUNCATE, Redshift la rechazará. En ese caso, sacar esta llamada a una
	 tarea aparte del paquete SSIS, después de este CALL.
-----------------------------------------------------------------------------*/
	--CALL ipa.pro_sobrecomisiones_valida(p_periodo, p_fecha_cargue_fuente);

END;
$$;
