CREATE OR REPLACE PROCEDURE ipa.pro_sobrecomisiones_valida(
    p_periodo INTEGER,
    p_fecha_cargue_fuente VARCHAR(20)
)
LANGUAGE plpgsql
AS $$
BEGIN
/*-------------------------------------------------------------------------------------------
IPA.PRO_SOBRECOMISIONES_VALIDA

2025/03/13 HDI MAC
	Version inicial
-------------------------------------------------------------------------------------------*/

/*-------------------------------------------------------------------------------------------
1.Definir Periodo, Fecha Cargue Fuente y ExtractID
-------------------------------------------------------------------------------------------*/
--declare p_periodo int = 202502;declare p_fecha_cargue_fuente varchar(20) = '20250205_095412'
RAISE INFO 'IPA.PRO_SOBRECOMISIONES_VALIDA % / %', p_periodo, p_fecha_cargue_fuente;

/*-------------------------------------------------------------------------------------------
2.Cargue data
-------------------------------------------------------------------------------------------*/
TRUNCATE TABLE ipa.dwh_valida;

insert into ipa.dwh_valida (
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
	,fecha_lectura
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
)
select 'COLGenerica' SAPExtractName --COLSobreComisiones
	,ex.ExtractID
	,ht.Mapped_SAPTransactionCode SAPTransactionCode
	,hl.Mapped_SAPLedger SAPLedger
	,hc.Mapped_SAPCompanyCode SAPCompanyCode
	,CAST(b.SAPDocumentDate AS VARCHAR(64)) --Utilice la fecha del sistema que figura en el nombre del archivo. YYYYMMDD 
	,CAST(b.SAPPostingDate AS VARCHAR(64)) --a menos que la fecha sea posterior al período de informe, de ser así, utilice la fecha de finalización del período. YYYYMMDD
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
	,CAST(sum(cast(b.valor_apunte_absoluto as numeric(18,0))) AS VARCHAR(64)) SAPAmount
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
	,TIMEZONE('America/Bogota', CAST(GETDATE() AS TIMESTAMPTZ)) AS fecha_lectura
	,to_char(b.fecha_ejecucion_dwh, 'YYYYMMDD_HH24MISS') fecha_cargue_fuente
	,CAST(b.periodo_contable AS INTEGER)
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
			,to_char(getdate(), 'YYYYMMDD')::int AS SAPDocumentDate
			,CASE
				WHEN to_char(getdate(), 'YYYYMM')::int = CAST(b.periodo_contable AS INTEGER)
					THEN to_char(getdate(), 'YYYYMMDD')::int
				ELSE to_char(dateadd(day, -1 * CAST(extract(day FROM getdate()) AS INTEGER), getdate()), 'YYYYMMDD')::int
			 END AS SAPPostingDate
		from middleware.dwh_sobrecomisiones_h b
		where CAST(b.periodo_contable AS INTEGER) = p_periodo
		-- Se conserva el filtro original (solo periodo).
		-- No agregar filtro por fecha de cargue: se respeta el original.
	) b
left join ipa.homologa_ledger hl
	on b.libro = hl.libro
left join ipa.homologa_transaction_code ht
	on hl.Mapped_SAPLedger = ht.SAPLedger
left join ipa.homologa_company hc
	on b.compania = hc.compania
--homologa_coa_gl_account
left join (select * from ipa.homologa_coa_gl_account where opcion = 1) hg1
	on b.compania = hg1.compania
	and b.cuenta_local = hg1.cuenta_local
	and b.subcuenta_local = hg1.subcuenta_local
	and b.tipo_movimiento_poliza = hg1.tipo_movimiento_poliza
left join (select * from ipa.homologa_coa_gl_account where opcion = 2) hg2
	on b.compania = hg2.compania
	and b.cuenta_local = hg2.cuenta_local
	and b.subcuenta_local = hg2.subcuenta_local
left join (select * from ipa.homologa_coa_gl_account where opcion = 3) hg3
	on b.compania = hg3.compania
	and b.cuenta_local = hg3.cuenta_local
--homologa_coa_country_gl_account
left join (select * from ipa.homologa_coa_country_gl_account where opcion = 1) hgc1
	on b.compania = hgc1.compania
	and b.cuenta_local = hgc1.cuenta_local
	and b.subcuenta_local = hgc1.subcuenta_local
left join (select * from ipa.homologa_coa_country_gl_account where opcion = 2) hgc2
	on b.compania = hgc2.compania
	and b.cuenta_local = hgc2.cuenta_local
left join (select * from ipa.homologa_coa_country_gl_account where opcion =31) hgc3
	on b.cuenta_local = hgc3.cuenta_local
	and b.subcuenta_local = hgc3.subcuenta_local
left join (select * from ipa.homologa_coa_country_gl_account where opcion =31) hgc4
	on b.cuenta_local = hgc4.cuenta_local
--
left join ipa.homologa_business_area hs
	on b.sucursal_contable = hs.sucursal_contable
--homologa_profit_center
left join (select * from amocom.homologa_profit_center where opcion = 1) pc1
	on b.ramo_contable = pc1.ramo_contable
	and b.ramo_prod = pc1.ramo_producto_tecnico
	and b.sucursal_prod = pc1.sucursal_contable
	and b.modalidad = pc1.modalidad
left join (select * from amocom.homologa_profit_center where opcion = 2) pc2
	on b.ramo_contable = pc2.ramo_contable
	and b.ramo_prod = pc2.ramo_producto_tecnico
	and b.sucursal_prod = pc2.sucursal_contable
left join (select * from amocom.homologa_profit_center where opcion = 3) pc3
	on b.ramo_contable = pc3.ramo_contable
	and b.ramo_prod = pc3.ramo_producto_tecnico
	and b.modalidad = pc3.modalidad
left join (select * from amocom.homologa_profit_center where opcion = 4) pc4
	on b.ramo_contable = pc4.ramo_contable
	and b.sucursal_prod = pc4.sucursal_contable
	and b.modalidad = pc4.modalidad
left join (select * from amocom.homologa_profit_center where opcion = 5) pc5
	on b.ramo_contable = pc5.ramo_contable
	and b.modalidad = pc5.modalidad
left join (select * from amocom.homologa_profit_center where opcion = 6) pc6
	on b.ramo_contable = pc6.ramo_contable
	and b.sucursal_prod = pc6.sucursal_contable
left join (select * from amocom.homologa_profit_center where opcion = 7) pc7
	on b.ramo_contable = pc7.ramo_contable
	and b.ramo_prod = pc7.ramo_producto_tecnico
left join (select * from amocom.homologa_profit_center where opcion = 8) pc8
	on b.ramo_contable = pc8.ramo_contable
cross join (select * from amocom.homologa_profit_center where opcion = 9) pc9
--
left join (select * from ipa.homologa_cost_center where opcion = 1) hcc1
	on b.unidad_negocio = hcc1.unidad_negocios
left join (select * from ipa.homologa_cost_center where opcion = 2) hcc2
	on hc.Mapped_SAPCompanyCode = hcc2.SAPCompanyCode
--
left join (select * from ipa.homologa_trading_partner where opcion = 1) htp1
	on b.cuenta_local = htp1.cuenta_local
	and b.subcuenta_local = htp1.subcuenta_local
left join (select * from ipa.homologa_trading_partner where opcion = 2) htp2
	on b.cuenta_local = htp2.cuenta_local
--
left join (select * from ipa.homologa_ri_code where opcion = 1) hrc1
	on b.cuenta_local = hrc1.cuenta_local
	and b.subcuenta_local = hrc1.subcuenta_local
left join (select * from ipa.homologa_ri_code where opcion = 2) hrc2
	on b.cuenta_local = hrc2.cuenta_local
--
left join ipa.homologa_channel hch
	on b.sucursal_contable = hch.sucursal_contable
left join ipa.homologa_code_block_1 hcb
	on b.cuenta_local = hcb.cuenta_local
	and b.subcuenta_local = hcb.subcuenta_local
join ipa.secuencia_extract_id ex
	on ex.interfaz = 'COLSOBRECOMISIONES'
	and ex.periodo_contable = p_periodo
	and ex.fecha_cargue_fuente = p_fecha_cargue_fuente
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
	,to_char(b.fecha_ejecucion_dwh, 'YYYYMMDD_HH24MISS')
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
;

/*-------------------------------------------------------------------------------------------
3.Trae valores por defecto
-------------------------------------------------------------------------------------------*/
TRUNCATE TABLE ipa.dwh_sobrecomisiones_valida;
insert into ipa.dwh_sobrecomisiones_valida (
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
	,fecha_lectura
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
)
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
		when coalesce(cc.SAPBusinessArea, '-') = '' then ''
		when coalesce(cc.SAPBusinessArea, '-') in ('O', 'R') and coalesce(a.SAPBusinessArea, '') = '' then vd.SAPBusinessArea
		else a.SAPBusinessArea
	end SAPBusinessArea
	,case
		when coalesce(cc.SAPProfitCenter, '-') = '' then ''
		when coalesce(cc.SAPProfitCenter, '-') in ('O', 'R') and coalesce(a.SAPProfitCenter, '') = '' then vd.SAPProfitCenter
		else a.SAPProfitCenter
	end SAPProfitCenter
	,case
		when coalesce(cc.SAPCostCenter, '-') = '' then ''
		when coalesce(cc.SAPCostCenter, '-') in ('O', 'R') and coalesce(a.SAPCostCenter, '') = '' then vd.SAPCostCenter
		else a.SAPCostCenter
	end SAPCostCenter
	,case
		when coalesce(cc.SAPTradingPartner, '-') = '' then ''
		when coalesce(cc.SAPTradingPartner, '-') in ('O', 'R') and coalesce(a.SAPTradingPartner, '') = '' then vd.SAPTradingPartner
		else a.SAPTradingPartner
	end SAPTradingPartner
	,case
		when coalesce(cc.SAPTransactionType, '-') = '' then ''
		when coalesce(cc.SAPTransactionType, '-') in ('O', 'R') and coalesce(a.SAPTransactionType, '') = '' then vd.SAPTransactionType
		else a.SAPTransactionType
	end SAPTransactionType
	,a.SAPAmount
	,a.SAPAmountInLocalCurrency
	,a.SAPAmountInSecondLocalCurrency
	,a.SAPAmountInThirdLocalCurrency
	,case
		when coalesce(cc.SAPAssignmentNumber, '-') = '' then ''
		when coalesce(cc.SAPAssignmentNumber, '-') in ('O', 'R') and coalesce(a.SAPAssignmentNumber, '') = '' then vd.SAPAssignmentNumber
		else a.SAPAssignmentNumber
	end SAPAssignmentNumber
	,a.SAPItemText
	,a.SAPTaxCode
	,case
		when coalesce(cc.SAPRICode, '-') = '' then ''
		when coalesce(cc.SAPRICode, '-') in ('O', 'R') and coalesce(a.SAPRICode, '') = '' then vd.SAPRICode
		else a.SAPRICode
	end SAPRICode
	,case
		when coalesce(cc.SAPUnderwritingYear, '-') = '' then ''
		when coalesce(cc.SAPUnderwritingYear, '-') in ('O', 'R') and coalesce(a.SAPUnderwritingYear, '') = '' then vd.SAPUnderwritingYear
		else a.SAPUnderwritingYear
	end SAPUnderwritingYear
	,case
		when coalesce(cc.SAPAccidentYear, '-') = '' then ''
		when coalesce(cc.SAPAccidentYear, '-') in ('O', 'R') and coalesce(a.SAPAccidentYear, '') = '' then vd.SAPAccidentYear
		else a.SAPAccidentYear
	end SAPAccidentYear
	,case
		when coalesce(cc.SAPRiskLocation, '-') = '' then ''
		when coalesce(cc.SAPRiskLocation, '-') in ('O', 'R') and coalesce(a.SAPRiskLocation, '') = '' then vd.SAPRiskLocation
		else a.SAPRiskLocation
	end SAPRiskLocation
	,case
		when coalesce(cc.SAPCATCode, '-') = '' then ''
		when coalesce(cc.SAPCATCode, '-') in ('O', 'R') and coalesce(a.SAPCATCode, '') = '' then vd.SAPCATCode
		else a.SAPCATCode
	end SAPCATCode
	,case
		when coalesce(cc.SAPASLOB, '-') = '' then ''
		when coalesce(cc.SAPASLOB, '-') in ('O', 'R') and coalesce(a.SAPASLOB, '') = '' then vd.SAPASLOB
		else a.SAPASLOB
	end SAPASLOB
	,case
		when coalesce(cc.SAPMovementType, '-') = '' then ''
		when coalesce(cc.SAPMovementType, '-') in ('O', 'R') and coalesce(a.SAPMovementType, '') = '' then vd.SAPMovementType
		else a.SAPMovementType
	end SAPMovementType
	,case
		when coalesce(cc.SAPCYPY, '-') = '' then ''
		when coalesce(cc.SAPCYPY, '-') in ('O', 'R') and coalesce(a.SAPCYPY, '') = '' then vd.SAPCYPY
		else a.SAPCYPY
	end SAPCYPY
	,case
		when coalesce(cc.SAPRLOB, '-') = '' then ''
		when coalesce(cc.SAPRLOB, '-') in ('O', 'R') and coalesce(a.SAPRLOB, '') = '' then vd.SAPRLOB
		else a.SAPRLOB
	end SAPRLOB
	,case
		when coalesce(cc.SAPChannel, '-') = '' then ''
		when coalesce(cc.SAPChannel, '-') in ('O', 'R') and coalesce(a.SAPChannel, '') = '' then vd.SAPChannel
		else a.SAPChannel
	end SAPChannel
	,case
		when coalesce(cc.SAPCountryGLAccount, '-') = '' then ''
		when coalesce(cc.SAPCountryGLAccount, '-') in ('O', 'R') and coalesce(a.SAPCountryGLAccount, '') = '' then vd.SAPCountryGLAccount
		else a.SAPCountryGLAccount
	end SAPCountryGLAccount
	,case
		when coalesce(cc.SAPCodeBlock1, '-') = '' then ''
		when coalesce(cc.SAPCodeBlock1, '-') in ('O', 'R') and coalesce(a.SAPCodeBlock1, '') = '' then vd.SAPCodeBlock1
		else a.SAPCodeBlock1
	end SAPCodeBlock1
	,a.fecha_lectura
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
from ipa.dwh_valida a
join ipa.homologa_campos_por_cuenta cc
	on a.SAPGLAccount = cc.SAPGLAccount
	and a.SAPCompanyCode = cc.SAPCompanyCode
join ipa.homologa_valores_default vd
	on vd.SAPExtractName = 'COLGenerica'
;

/*-------------------------------------------------------------------------------------------

-------------------------------------------------------------------------------------------*/
END;
$$;