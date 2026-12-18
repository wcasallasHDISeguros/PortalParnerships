/*
VALIDACION DE CIFRAS | SQL SERVER (T-SQL)
Fuente: IPA.PRO_SOBRECOMISIONES_VALIDA, version original 2025/03/13.
Solo lectura: se reemplazan los dos INSERT y TRUNCATE por CTE.
No se ejecuta el SP ni se leen las tablas de trabajo del cargue anterior.
Se mantienen JOIN, CASE, homologaciones, agrupaciones y HAVING originales.
El origen se filtra solo por periodo, tal como en el SP original.
La fecha de cargue parametrizada se usa en la tabla de control ExtractID.
fecha_lectura se omite: no interviene en las cifras ni en las homologaciones.
Las fechas SAP calculadas con GETDATE() se conservan, pero no se comparan.
Sin INSERT fisico, no se reproducen conversiones a tipos/longitudes de destino
ni eventuales DEFAULT o triggers: validar aparte si hay discrepancias.
Ejecutar el bloque completo en una misma sesion.
Comparar con el script Redshift usando mismos datos y homologaciones.
*/
DECLARE @p_periodo INT = 202605;
DECLARE @p_fecha_cargue_fuente VARCHAR(20) = '20260521_155626';

;WITH
dwh_valida (
SAPExtractName
	,ExtractID
	,SAPTransactionCode
	,SAPLedger
	,SAPCompanyCode
	,SAPDocumentDate
	,SAPPostingDate
	,SAPExchangeRate
	,SAPDocumentType
	,SAPReference
	,SAPCurrencyKey
	,SAPDocumentHeaderText
	,SAPReversalReason
	,SAPReversalDate
	,SAPGLAccount
	,SAPBusinessArea
	,SAPProfitCenter
	,SAPCostCenter
	,SAPTradingPartner
	,SAPTransactionType
	,SAPAmount
	,SAPAmountInLocalCurrency
	,SAPAmountInSecondLocalCurrency
	,SAPAmountInThirdLocalCurrency
	,SAPAssignmentNumber
	,SAPItemText
	,SAPTaxCode
	,SAPRICode
	,SAPUnderwritingYear
	,SAPAccidentYear
	,SAPRiskLocation
	,SAPCATCode
	,SAPASLOB
	,SAPMovementType
	,SAPCYPY
	,SAPRLOB
	,SAPChannel
	,SAPCountryGLAccount
	,SAPCodeBlock1
	,fecha_cargue_fuente
	,periodo_contable
	--
	,interface
	,fecha_contabilizacion
	,compania
	,ramo_contable
	,sucursal_lider
	,sucursal_contable
	,libro
	,tipo_documento_contable
	,cuenta_local
	,subcuenta_local
	,naturaleza_apunte_contable
	,ramo_producto_tecnico
	,modalidad
) AS (
select 'COLGenerica' SAPExtractName --COLSobreComisiones
	,ex.ExtractID
	,ht.Mapped_SAPTransactionCode SAPTransactionCode
	,hl.Mapped_SAPLedger SAPLedger
	,hc.Mapped_SAPCompanyCode SAPCompanyCode
	,b.SAPDocumentDate --Utilice la fecha del sistema que figura en el nombre del archivo. YYYYMMDD 
	,b.SAPPostingDate --a menos que la fecha sea posterior al período de informe, de ser así, utilice la fecha de finalización del período. YYYYMMDD
	,'' SAPExchangeRate
	,'YI' SAPDocumentType
	,ex.ExtractID SAPReference
	,b.moneda SAPCurrencyKey
	,'COLGenerica' SAPDocumentHeaderText
	,'' SAPReversalReason
	,'' SAPReversalDate
	,coalesce(hg1.Mapped_SAPGLAccount, hg2.Mapped_SAPGLAccount, hg3.Mapped_SAPGLAccount) SAPGLAccount
	,hs.Mapped_SAPBusinessArea SAPBusinessArea
	,coalesce(pc1.mapped_sapprofitcenter, pc2.mapped_sapprofitcenter, pc3.mapped_sapprofitcenter, pc4.mapped_sapprofitcenter, pc5.mapped_sapprofitcenter, pc6.mapped_sapprofitcenter, pc7.mapped_sapprofitcenter, pc8.mapped_sapprofitcenter, pc9.mapped_sapprofitcenter) SAPProfitCenter
	,coalesce(hcc1.Mapped_SAPCostCenter, hcc2.Mapped_SAPCostCenter) SAPCostCenter
	,coalesce(htp1.Mapped_SAPTradingPartner, htp2.Mapped_SAPTradingPartner, '') SAPTradingPartner --de no encontrarse en la tabla de homologación debe ir vacío
	,'' SAPTransactionType
	,sum(cast(b.valor_apunte_absoluto as numeric(18,0))) SAPAmount
	,'' SAPAmountInLocalCurrency
	,'' SAPAmountInSecondLocalCurrency
	,'' SAPAmountInThirdLocalCurrency
	,'-1' SAPAssignmentNumber
	,'' SAPItemText
	,'' SAPTaxCode
	,coalesce(hrc1.Mapped_SAPRiCode, hrc2.Mapped_SAPRiCode, '') SAPRICode --de no encontrarse en la tabla de homologación debe ir vacío
	,'' SAPUnderwritingYear
	,'' SAPAccidentYear
	,'' SAPRiskLocation
	,'' SAPCATCode
	,'' SAPASLOB
	,'' SAPMovementType
	,'' SAPCYPY
	,'' SAPRLOB
	,hch.Mapped_SAPChannel SAPChannel
	,coalesce(hgc1.Mapped_SAPCountryGLAccount, hgc2.Mapped_SAPCountryGLAccount, hgc3.Mapped_SAPCountryGLAccount, hgc4.Mapped_SAPCountryGLAccount) SAPCountryGLAccount
	,coalesce(hcb.Mapped_SAPCodeBlock1, '') SAPCodeBlock1	--de no encontrarse en la tabla de homologación debe ir vacío	
	,format (b.fecha_ejecucion_dwh, 'yyyyMMdd_HHmmss') fecha_cargue_fuente
	,b.periodo_contable
	--
	,b.interface
	,b.fecha_contabilizacion
	,b.compania
	,b.ramo_contable
	,b.sucursal_lider
	,b.sucursal_contable
	,b.libro
	,b.Tipo_Documento_Contable
	,b.cuenta_local
	,b.subcuenta_local
	,b.naturaleza_apunte_contable
	,b.ramo_producto_tecnico
	,b.modalidad
--select count(1), count(1) - 5239565--5'239,565
from (
		select b.*
			,b.sucursal_contable sucursal_prod
			,b.ramo_producto_tecnico ramo_prod 
			,year(getdate()) * 10000 + month(getdate()) * 100 + day(getdate()) SAPDocumentDate --Utilice la fecha del sistema que figura en el nombre del archivo. YYYYMMDD 
			,case
				when year(getdate()) * 100 + month(getdate()) = convert(int, b.periodo_contable) 
					then year(getdate()) * 10000 + month(getdate()) * 100 + day(getdate()) 
				else year(dateadd(dd, -day(getdate()), getdate())) * 10000 + month(dateadd(dd, -day(getdate()), getdate())) * 100 + day(dateadd(dd, -day(getdate()), getdate()))
			end SAPPostingDate --a menos que la fecha sea posterior al período de informe, de ser así, utilice la fecha de finalización del período. YYYYMMDD
		from liberty.middleware.dwh_sobrecomisiones_h b
		where b.periodo_contable = @p_periodo
	) b
left join liberty.ipa.homologa_ledger hl
	on b.libro = hl.libro
left join liberty.ipa.homologa_transaction_code ht
	on hl.Mapped_SAPLedger = ht.SAPLedger
left join liberty.ipa.homologa_company hc
	on b.compania = hc.compania
--homologa_coa_gl_account
left join (select * from liberty.ipa.homologa_coa_gl_account where opcion = 1) hg1
	on b.compania = hg1.compania
	and b.cuenta_local = hg1.cuenta_local
	and b.subcuenta_local = hg1.subcuenta_local
	and b.tipo_movimiento_poliza = hg1.tipo_movimiento_poliza
left join (select * from liberty.ipa.homologa_coa_gl_account where opcion = 2) hg2
	on b.compania = hg2.compania
	and b.cuenta_local = hg2.cuenta_local
	and b.subcuenta_local = hg2.subcuenta_local
left join (select * from liberty.ipa.homologa_coa_gl_account where opcion = 3) hg3
	on b.compania = hg3.compania
	and b.cuenta_local = hg3.cuenta_local
--homologa_coa_country_gl_account
left join (select * from liberty.ipa.homologa_coa_country_gl_account where opcion = 1) hgc1
	on b.compania = hgc1.compania
	and b.cuenta_local = hgc1.cuenta_local
	and b.subcuenta_local = hgc1.subcuenta_local
left join (select * from liberty.ipa.homologa_coa_country_gl_account where opcion = 2) hgc2
	on b.compania = hgc2.compania
	and b.cuenta_local = hgc2.cuenta_local
left join (select * from liberty.ipa.homologa_coa_country_gl_account where opcion =31) hgc3
	on b.cuenta_local = hgc3.cuenta_local
	and b.subcuenta_local = hgc3.subcuenta_local
left join (select * from liberty.ipa.homologa_coa_country_gl_account where opcion =31) hgc4
	on b.cuenta_local = hgc4.cuenta_local
--
left join liberty.ipa.homologa_business_area hs
	on b.sucursal_contable = hs.sucursal_contable
--homologa_profit_center
left join (select * from liberty.amocom.homologa_profit_center where opcion = 1) pc1
	on b.ramo_contable = pc1.ramo_contable
	and b.ramo_prod = pc1.ramo_producto_tecnico
	and b.sucursal_prod = pc1.sucursal_contable
	and b.modalidad = pc1.modalidad
left join (select * from liberty.amocom.homologa_profit_center where opcion = 2) pc2
	on b.ramo_contable = pc2.ramo_contable
	and b.ramo_prod = pc2.ramo_producto_tecnico
	and b.sucursal_prod = pc2.sucursal_contable
left join (select * from liberty.amocom.homologa_profit_center where opcion = 3) pc3
	on b.ramo_contable = pc3.ramo_contable
	and b.ramo_prod = pc3.ramo_producto_tecnico
	and b.modalidad = pc3.modalidad
left join (select * from liberty.amocom.homologa_profit_center where opcion = 4) pc4
	on b.ramo_contable = pc4.ramo_contable
	and b.sucursal_prod = pc4.sucursal_contable
	and b.modalidad = pc4.modalidad
left join (select * from liberty.amocom.homologa_profit_center where opcion = 5) pc5
	on b.ramo_contable = pc5.ramo_contable
	and b.modalidad = pc5.modalidad
left join (select * from liberty.amocom.homologa_profit_center where opcion = 6) pc6
	on b.ramo_contable = pc6.ramo_contable
	and b.sucursal_prod = pc6.sucursal_contable
left join (select * from liberty.amocom.homologa_profit_center where opcion = 7) pc7
	on b.ramo_contable = pc7.ramo_contable
	and b.ramo_prod = pc7.ramo_producto_tecnico
left join (select * from liberty.amocom.homologa_profit_center where opcion = 8) pc8
	on b.ramo_contable = pc8.ramo_contable
cross join (select * from liberty.amocom.homologa_profit_center where opcion = 9) pc9
--
left join (select * from liberty.ipa.homologa_cost_center where opcion = 1) hcc1
	on b.unidad_negocio = hcc1.unidad_negocios
left join (select * from liberty.ipa.homologa_cost_center where opcion = 2) hcc2
	on hc.Mapped_SAPCompanyCode = hcc2.SAPCompanyCode
--
left join (select * from liberty.ipa.homologa_trading_partner where opcion = 1) htp1
	on b.cuenta_local = htp1.cuenta_local
	and b.subcuenta_local = htp1.subcuenta_local
left join (select * from liberty.ipa.homologa_trading_partner where opcion = 2) htp2
	on b.cuenta_local = htp2.cuenta_local
--
left join (select * from liberty.ipa.homologa_ri_code where opcion = 1) hrc1
	on b.cuenta_local = hrc1.cuenta_local
	and b.subcuenta_local = hrc1.subcuenta_local
left join (select * from liberty.ipa.homologa_ri_code where opcion = 2) hrc2
	on b.cuenta_local = hrc2.cuenta_local
--
left join liberty.ipa.homologa_channel hch
	on b.sucursal_contable = hch.sucursal_contable
left join liberty.ipa.homologa_code_block_1 hcb
	on b.cuenta_local = hcb.cuenta_local
	and b.subcuenta_local = hcb.subcuenta_local
join liberty.ipa.secuencia_extract_id ex
	on ex.interfaz = 'COLSOBRECOMISIONES'
	and ex.periodo_contable = @p_periodo
	and ex.fecha_cargue_fuente = @p_fecha_cargue_fuente
	and ex.SAPCompanyCode = hc.Mapped_SAPCompanyCode
group by ex.ExtractID
	,ht.Mapped_SAPTransactionCode
	,hl.Mapped_SAPLedger
	,hc.Mapped_SAPCompanyCode
	,b.SAPDocumentDate --Utilice la fecha del sistema que figura en el nombre del archivo. YYYYMMDD 
	,b.SAPPostingDate --a menos que la fecha sea posterior al período de informe, de ser así, utilice la fecha de finalización del período. YYYYMMDD
	--,'YI' SAPDocumentType	--YI Aplica para todos los documentos automáticos 
	,b.moneda
	,coalesce(hg1.Mapped_SAPGLAccount, hg2.Mapped_SAPGLAccount, hg3.Mapped_SAPGLAccount)
	,hs.Mapped_SAPBusinessArea
	,coalesce(pc1.mapped_sapprofitcenter, pc2.mapped_sapprofitcenter, pc3.mapped_sapprofitcenter, pc4.mapped_sapprofitcenter, pc5.mapped_sapprofitcenter, pc6.mapped_sapprofitcenter, pc7.mapped_sapprofitcenter, pc8.mapped_sapprofitcenter, pc9.mapped_sapprofitcenter)
	,coalesce(hcc1.Mapped_SAPCostCenter, hcc2.Mapped_SAPCostCenter)
	,coalesce(htp1.Mapped_SAPTradingPartner, htp2.Mapped_SAPTradingPartner, '')
	,coalesce(hrc1.Mapped_SAPRiCode, hrc2.Mapped_SAPRiCode, '')
	,hch.Mapped_SAPChannel
	,coalesce(hgc1.Mapped_SAPCountryGLAccount, hgc2.Mapped_SAPCountryGLAccount, hgc3.Mapped_SAPCountryGLAccount, hgc4.Mapped_SAPCountryGLAccount)
	,hcb.Mapped_SAPCodeBlock1
	,b.periodo_contable
	,format (b.fecha_ejecucion_dwh, 'yyyyMMdd_HHmmss')
	--
	,b.interface
	,b.fecha_contabilizacion
	,b.compania
	,b.ramo_contable
	,b.sucursal_lider
	,b.sucursal_contable
	,b.libro
	,b.Tipo_Documento_Contable
	,b.cuenta_local
	,b.subcuenta_local
	,b.naturaleza_apunte_contable
	,b.ramo_producto_tecnico
	,b.modalidad
having sum(cast(b.valor_apunte_absoluto as numeric(18,0))) <> 0
),

dwh_sobrecomisiones_valida (
SAPExtractName
	,ExtractID
	,SAPTransactionCode
	,SAPLedger
	,SAPCompanyCode
	,SAPDocumentDate
	,SAPPostingDate
	,SAPExchangeRate
	,SAPDocumentType
	,SAPReference
	,SAPCurrencyKey
	,SAPDocumentHeaderText
	,SAPReversalReason
	,SAPReversalDate
	,SAPGLAccount
	,SAPBusinessArea
	,SAPProfitCenter
	,SAPCostCenter
	,SAPTradingPartner
	,SAPTransactionType
	,SAPAmount
	,SAPAmountInLocalCurrency
	,SAPAmountInSecondLocalCurrency
	,SAPAmountInThirdLocalCurrency
	,SAPAssignmentNumber
	,SAPItemText
	,SAPTaxCode
	,SAPRICode
	,SAPUnderwritingYear
	,SAPAccidentYear
	,SAPRiskLocation
	,SAPCATCode
	,SAPASLOB
	,SAPMovementType
	,SAPCYPY
	,SAPRLOB
	,SAPChannel
	,SAPCountryGLAccount
	,SAPCodeBlock1

	,fecha_cargue_fuente
	,periodo_contable
	--
	,interface
	,fecha_contabilizacion
	,compania
	,ramo_contable
	,sucursal_lider
	,sucursal_contable
	,libro
	,tipo_documento_contable
	,cuenta_local
	,subcuenta_local
	,naturaleza_apunte_contable
	,ramo_producto_tecnico
	,modalidad
) AS (
select a.SAPExtractName
	,a.ExtractID
	,a.SAPTransactionCode
	,a.SAPLedger
	,a.SAPCompanyCode
	,a.SAPDocumentDate
	,a.SAPPostingDate
	,a.SAPExchangeRate
	,a.SAPDocumentType
	,a.SAPReference
	,a.SAPCurrencyKey
	,a.SAPDocumentHeaderText
	,a.SAPReversalReason
	,a.SAPReversalDate
	,a.SAPGLAccount
	,case
		when isnull(cc.SAPBusinessArea, '-') = '' then ''
		when isnull(cc.SAPBusinessArea, '-') in ('O', 'R') and isnull(a.SAPBusinessArea, '') = '' then vd.SAPBusinessArea
		else a.SAPBusinessArea
	end SAPBusinessArea
	,case
		when isnull(cc.SAPProfitCenter, '-') = '' then ''
		when isnull(cc.SAPProfitCenter, '-') in ('O', 'R') and isnull(a.SAPProfitCenter, '') = '' then vd.SAPProfitCenter
		else a.SAPProfitCenter
	end SAPProfitCenter
	,case
		when isnull(cc.SAPCostCenter, '-') = '' then ''
		when isnull(cc.SAPCostCenter, '-') in ('O', 'R') and isnull(a.SAPCostCenter, '') = '' then vd.SAPCostCenter
		else a.SAPCostCenter
	end SAPCostCenter
	,case
		when isnull(cc.SAPTradingPartner, '-') = '' then ''
		when isnull(cc.SAPTradingPartner, '-') in ('O', 'R') and isnull(a.SAPTradingPartner, '') = '' then vd.SAPTradingPartner
		else a.SAPTradingPartner
	end SAPTradingPartner
	,case
		when isnull(cc.SAPTransactionType, '-') = '' then ''
		when isnull(cc.SAPTransactionType, '-') in ('O', 'R') and isnull(a.SAPTransactionType, '') = '' then vd.SAPTransactionType
		else a.SAPTransactionType
	end SAPTransactionType
	,a.SAPAmount
	,a.SAPAmountInLocalCurrency
	,a.SAPAmountInSecondLocalCurrency
	,a.SAPAmountInThirdLocalCurrency
	,case
		when isnull(cc.SAPAssignmentNumber, '-') = '' then ''
		when isnull(cc.SAPAssignmentNumber, '-') in ('O', 'R') and isnull(a.SAPAssignmentNumber, '') = '' then vd.SAPAssignmentNumber
		else a.SAPAssignmentNumber
	end SAPAssignmentNumber
	,a.SAPItemText
	,a.SAPTaxCode
	,case
		when isnull(cc.SAPRICode, '-') = '' then ''
		when isnull(cc.SAPRICode, '-') in ('O', 'R') and isnull(a.SAPRICode, '') = '' then vd.SAPRICode
		else a.SAPRICode
	end SAPRICode
	,case
		when isnull(cc.SAPUnderwritingYear, '-') = '' then ''
		when isnull(cc.SAPUnderwritingYear, '-') in ('O', 'R') and isnull(a.SAPUnderwritingYear, '') = '' then vd.SAPUnderwritingYear
		else a.SAPUnderwritingYear
	end SAPUnderwritingYear
	,case
		when isnull(cc.SAPAccidentYear, '-') = '' then ''
		when isnull(cc.SAPAccidentYear, '-') in ('O', 'R') and isnull(a.SAPAccidentYear, '') = '' then vd.SAPAccidentYear
		else a.SAPAccidentYear
	end SAPAccidentYear
	,case
		when isnull(cc.SAPRiskLocation, '-') = '' then ''
		when isnull(cc.SAPRiskLocation, '-') in ('O', 'R') and isnull(a.SAPRiskLocation, '') = '' then vd.SAPRiskLocation
		else a.SAPRiskLocation
	end SAPRiskLocation
	,case
		when isnull(cc.SAPCATCode, '-') = '' then ''
		when isnull(cc.SAPCATCode, '-') in ('O', 'R') and isnull(a.SAPCATCode, '') = '' then vd.SAPCATCode
		else a.SAPCATCode
	end SAPCATCode
	,case
		when isnull(cc.SAPASLOB, '-') = '' then ''
		when isnull(cc.SAPASLOB, '-') in ('O', 'R') and isnull(a.SAPASLOB, '') = '' then vd.SAPASLOB
		else a.SAPASLOB
	end SAPASLOB
	,case
		when isnull(cc.SAPMovementType, '-') = '' then ''
		when isnull(cc.SAPMovementType, '-') in ('O', 'R') and isnull(a.SAPMovementType, '') = '' then vd.SAPMovementType
		else a.SAPMovementType
	end SAPMovementType
	,case
		when isnull(cc.SAPCYPY, '-') = '' then ''
		when isnull(cc.SAPCYPY, '-') in ('O', 'R') and isnull(a.SAPCYPY, '') = '' then vd.SAPCYPY
		else a.SAPCYPY
	end SAPCYPY
	,case
		when isnull(cc.SAPRLOB, '-') = '' then ''
		when isnull(cc.SAPRLOB, '-') in ('O', 'R') and isnull(a.SAPRLOB, '') = '' then vd.SAPRLOB
		else a.SAPRLOB
	end SAPRLOB
	,case
		when isnull(cc.SAPChannel, '-') = '' then ''
		when isnull(cc.SAPChannel, '-') in ('O', 'R') and isnull(a.SAPChannel, '') = '' then vd.SAPChannel
		else a.SAPChannel
	end SAPChannel
	,case
		when isnull(cc.SAPCountryGLAccount, '-') = '' then ''
		when isnull(cc.SAPCountryGLAccount, '-') in ('O', 'R') and isnull(a.SAPCountryGLAccount, '') = '' then vd.SAPCountryGLAccount
		else a.SAPCountryGLAccount
	end SAPCountryGLAccount
	,case
		when isnull(cc.SAPCodeBlock1, '-') = '' then ''
		when isnull(cc.SAPCodeBlock1, '-') in ('O', 'R') and isnull(a.SAPCodeBlock1, '') = '' then vd.SAPCodeBlock1
		else a.SAPCodeBlock1
	end SAPCodeBlock1

	,a.fecha_cargue_fuente
	,a.periodo_contable
	--
	,a.interface
	,a.fecha_contabilizacion
	,a.compania
	,a.ramo_contable
	,a.sucursal_lider
	,a.sucursal_contable
	,a.libro
	,a.Tipo_Documento_Contable
	,a.cuenta_local
	,a.subcuenta_local
	,a.naturaleza_apunte_contable
	,a.ramo_producto_tecnico
	,a.modalidad
from dwh_valida a
join liberty.ipa.homologa_campos_por_cuenta cc
	on a.SAPGLAccount = cc.SAPGLAccount
	and a.SAPCompanyCode = cc.SAPCompanyCode
join liberty.ipa.homologa_valores_default vd
	on vd.SAPExtractName = 'COLGenerica'
),

movimientos AS (
    SELECT '01. DWH_VALIDA' AS etapa,
        periodo_contable,
        fecha_cargue_fuente,
        extractid,
        sapcompanycode,
        sapcurrencykey,
        sapglaccount,
        CAST(sapamount AS NUMERIC(38,0)) AS importe
    FROM dwh_valida
    WHERE periodo_contable = @p_periodo

    UNION ALL

    SELECT '02. DWH_SOBRECOMISIONES_VALIDA' AS etapa,
        periodo_contable,
        fecha_cargue_fuente,
        extractid,
        sapcompanycode,
        sapcurrencykey,
        sapglaccount,
        CAST(sapamount AS NUMERIC(38,0)) AS importe
    FROM dwh_sobrecomisiones_valida
    WHERE periodo_contable = @p_periodo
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
