-- ===================================================================================
-- HDI Seguros Colombia | Proyecto Middleware | IPA-07-2 Genera IPA
-- Migracion SQL Server a Amazon Redshift
-- Ingeniero: Wilson Casallas Castro | Proveedor/Outsourcing: Kibernum
-- Fecha: 2026-12-22
-- Procedimiento: ipa.pro_reaseguros_valida
--
-- Base de datos: liberty | Esquemas productivos (sin tablas de pruebas).
-- Fuente: middleware.base_reaseguros_h (cargada por IPA-07-1).
-- Se conserva el filtro ORIGINAL solo por MDPEK; p_fecha_cargue_fuente no filtra la fuente.
-- El parametro de fecha se utiliza para el ExtractID en el SP principal.
-- La fecha_cargue_fuente de las salidas conserva la regla original de fecha de ejecucion,
-- no se sustituye por el parametro. fecha_lectura se ingesta en hora de Bogota.
-- TRUNCATE -> DELETE sin WHERE en tablas de trabajo: evita el COMMIT implicito.
-- Cada CALL se ejecuta en modo atomico; no ejecutar ambas llamadas simultaneamente.
-- Validacion: conserva la agrupacion detallada y los valores por defecto.
-- Se ejecuta despues de ipa.pro_reaseguros desde SSIS con los mismos parametros.
-- Las homologaciones, COALESCE, signo del importe, agrupaciones y HAVING se conservan.
-- Verificar existencia de tablas y tipos reales de destino antes de ejecutar.
-- Adaptacion estatica: no ejecutado contra Redshift.
-- ===================================================================================

CREATE OR REPLACE PROCEDURE ipa.pro_reaseguros_valida(
    p_periodo INTEGER,
    p_fecha_cargue_fuente VARCHAR(20)
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_fecha_proceso TIMESTAMP;
BEGIN
    -- GETDATE usa la zona horaria de la sesion; se evita el doble ajuste de -5 horas.
    v_fecha_proceso := CONVERT_TIMEZONE(
        CURRENT_SETTING('timezone'), 'America/Bogota', GETDATE()
    );

/*-------------------------------------------------------------------------------------------
IPA.PRO_REASEGUROS_VALIDA

2025/03/13 HDI MAC
	Version inicial
-------------------------------------------------------------------------------------------*/

/*-------------------------------------------------------------------------------------------
1.Definir Periodo, Fecha Cargue Fuente y ExtractID
-------------------------------------------------------------------------------------------*/

RAISE INFO 'IPA.PRO_REASEGUROS_VALIDA % / %', p_periodo, p_fecha_cargue_fuente;

/*-------------------------------------------------------------------------------------------
2.Cargue data
-------------------------------------------------------------------------------------------*/
DELETE FROM ipa.dwh_valida;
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
	,SAPRefKey3
	,SAPRefKey2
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
select 'COLReaseguros' SAPExtractName
	,ex.ExtractID
	,ht.Mapped_SAPTransactionCode SAPTransactionCode
	,hl.Mapped_SAPLedger SAPLedger
	,hc.Mapped_SAPCompanyCode SAPCompanyCode
	,CAST(b.SAPDocumentDate AS VARCHAR(64)) SAPDocumentDate --Utilice la fecha del sistema que figura en el nombre del archivo. YYYYMMDD 
	,CAST(b.SAPPostingDate AS VARCHAR(64)) SAPPostingDate --a menos que la fecha sea posterior al período de informe, de ser así, utilice la fecha de finalización del período. YYYYMMDD
	,'' SAPExchangeRate
	,'YI' SAPDocumentType
	,ex.ExtractID SAPReference
	,b.mdcrcd SAPCurrencyKey
	,'COLReaseguros' SAPDocumentHeaderText
	,'' SAPReversalReason
	,'' SAPReversalDate
	,coalesce(hg2.Mapped_SAPGLAccount, hg3.Mapped_SAPGLAccount) SAPGLAccount
	,hs.Mapped_SAPBusinessArea SAPBusinessArea
	,coalesce(pc1.mapped_sapprofitcenter, pc2.mapped_sapprofitcenter, pc3.mapped_sapprofitcenter, pc4.mapped_sapprofitcenter, pc5.mapped_sapprofitcenter, pc6.mapped_sapprofitcenter, pc7.mapped_sapprofitcenter, pc8.mapped_sapprofitcenter, pc9.mapped_sapprofitcenter) SAPProfitCenter
	,coalesce(hcc1.Mapped_SAPCostCenter, hcc2.Mapped_SAPCostCenter) SAPCostCenter
	,coalesce(htp1.Mapped_SAPTradingPartner, htp2.Mapped_SAPTradingPartner, htp3.Mapped_SAPTradingPartner, htp4.Mapped_SAPTradingPartner, htp5.Mapped_SAPTradingPartner, '') Mapped_SAPTradingPartner
	,'' SAPTransactionType
	,CAST(sum(b.mdaag) AS VARCHAR(64)) SAPAmount
	,CAST(sum(b.mdaag) AS VARCHAR(64)) SAPAmountInLocalCurrency
	,'' SAPAmountInSecondLocalCurrency
	,'' SAPAmountInThirdLocalCurrency
	,'-1' SAPAssignmentNumber
	,left(b.mddl1, 50) SAPItemText
	,'' SAPTaxCode
	,coalesce(hrc1.Mapped_SAPRiCode, '') SAPRICode --de no encontrarse en la tabla de homologación debe ir vacío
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
	,'' SAPRefKey3
	,b.mdtcn SAPRefKey2
	,v_fecha_proceso AS fecha_lectura
	,TO_CHAR(v_fecha_proceso, 'YYYYMMDD_HH24MISS') fecha_cargue_fuente
	,CAST(b.mdpek AS INTEGER) periodo_contable
	--
	,b.mdint interface
	,b.mdcnt fecha_contabilizacion
	,b.mdco compania
	,b.mdrc ramo_contable
	,b.mdsul sucursal_lider
	,b.mdsuc sucursal_contable
	,b.mdlt libro
	,b.mddct Tipo_Documento_Contable --**NUEVO
	,b.mdobj cuenta_local
	,b.mdsct subcuenta_local
	,b.mdnat naturaleza_apunte_contable
	,b.mdprt ramo_producto_tecnico
	,b.mdmod modalidad
from (
		select b.*
			,b.mdrc ramo_contable
			,b.mdsul sucursal_prod --sucursal_contable tiene valores diferentes
			,b.mdprt ramo_prod
			,b.mdmod modalidad
			,CAST(TO_CHAR(v_fecha_proceso, 'YYYYMMDD') AS INTEGER) SAPDocumentDate --Utilice la fecha del sistema que figura en el nombre del archivo. YYYYMMDD 
			,case
				when CAST(TO_CHAR(v_fecha_proceso, 'YYYYMM') AS INTEGER) = CAST(b.mdpek AS INTEGER) 
					then CAST(TO_CHAR(v_fecha_proceso, 'YYYYMMDD') AS INTEGER) 
				else CAST(TO_CHAR(DATEADD(day, -1, DATE_TRUNC('month', v_fecha_proceso)), 'YYYYMMDD') AS INTEGER)
			end SAPPostingDate --a menos que la fecha sea posterior al período de informe, de ser así, utilice la fecha de finalización del período. YYYYMMDD
		from (
				select mdint
					,mdrc
					,mdsul
					,mdsuc
					,mdprt
					,mdmod
					,mdss
					,mdpek
					,mdlt
					,mdco
					,mdobj
					,mdsct
					,mdtmp
					,mdmcu
					,mdcrcd
					,(CASE WHEN mdnat = 'H' THEN -1 ELSE 1 END) * CAST(mdaag AS NUMERIC(18,0)) mdaag
					,mddl1
					,mdare
					,mdrea
					,CASE WHEN TRIM(CAST(mdcon AS VARCHAR(500))) = '' THEN 0 ELSE CAST(mdcon AS INTEGER) END mdcon
					,mdtco
					,mdtcn --numero_id
					,mdcen --codigo_entidad
					,mdcnt
					,mddct
					,mdnat
				from middleware.base_reaseguros_h
				where CAST(mdpek AS INTEGER) = p_periodo
			) b
	) b
left join ipa.homologa_ledger_reaseguros hl
	on b.mdlt = hl.libro
left join ipa.homologa_transaction_code ht
	on hl.Mapped_SAPLedger = ht.SAPLedger
left join ipa.homologa_company_reaseguros hc
	on b.mdco = hc.compania
--homologa_coa_gl_account
left join (select * from ipa.homologa_coa_gl_account_reaseguros where opcion = 2) hg2
	on b.mdco = hg2.compania
	and b.mdobj = hg2.cuenta_local
	and b.mdsct = hg2.subcuenta_local
left join (select * from ipa.homologa_coa_gl_account_reaseguros where opcion = 3) hg3
	on b.mdco = hg3.compania
	and b.mdobj = hg3.cuenta_local
--homologa_coa_country_gl_account
left join (select * from ipa.homologa_coa_country_gl_account_reaseguros where opcion = 1) hgc1
	on b.mdco = hgc1.compania
	and b.mdobj = hgc1.cuenta_local
	and b.mdsct = hgc1.subcuenta_local
left join (select * from ipa.homologa_coa_country_gl_account_reaseguros where opcion = 2) hgc2
	on b.mdco = hgc2.compania
	and b.mdobj = hgc2.cuenta_local
left join (select * from ipa.homologa_coa_country_gl_account_reaseguros where opcion =31) hgc3
	on b.mdobj = hgc3.cuenta_local
	and b.mdsct = hgc3.subcuenta_local
left join (select * from ipa.homologa_coa_country_gl_account_reaseguros where opcion =31) hgc4
	on b.mdobj = hgc4.cuenta_local
--
left join ipa.homologa_business_area_reaseguros hs
	on b.mdsul = hs.sucursal_contable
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
left join (select * from ipa.homologa_cost_center_reaseguros where opcion = 1) hcc1
	on b.mdmcu = hcc1.unidad_negocios
left join (select * from ipa.homologa_cost_center_reaseguros where opcion = 2) hcc2
	on hc.Mapped_SAPCompanyCode = hcc2.SAPCompanyCode
--
left join (select * from ipa.homologa_trading_partner_reaseguros where opcion = 1) htp1
	on b.mdlt= htp1.libro
	and b.mdcen = htp1.codigo_entidad
left join (select * from ipa.homologa_trading_partner_reaseguros where opcion = 2) htp2
	on b.mdlt= htp2.libro
	and b.mdare = CAST(htp2.afiliado_reaseguros AS VARCHAR(30))
	and b.mdrea = htp2.codigo_reasegurador
	and b.mdcon = htp2.numero_contrato
left join (select * from ipa.homologa_trading_partner_reaseguros where opcion = 3) htp3
	on b.mdlt= htp3.libro
	and b.mdare = CAST(htp3.afiliado_reaseguros AS VARCHAR(30))
	and b.mdrea = htp3.codigo_reasegurador
left join (select * from ipa.homologa_trading_partner_reaseguros where opcion = 4) htp4
	on b.mdlt= htp4.libro
	and b.mdrea = htp4.codigo_reasegurador
left join (select * from ipa.homologa_trading_partner_reaseguros where opcion = 5) htp5
	on b.mdlt= htp5.libro
	and b.mdare = CAST(htp5.afiliado_reaseguros AS VARCHAR(30))
--
left join ipa.homologa_ri_code_reaseguros hrc1
	on b.mdtco = hrc1.tipo_contrato
left join ipa.homologa_channel_reaseguros hch
	on b.mdsul = hch.sucursal_contable
left join ipa.homologa_code_block_1_reaseguros hcb
	on b.mdobj = hcb.cuenta_local
	and b.mdsct = hcb.subcuenta_local
join ipa.secuencia_extract_id ex
	on ex.interfaz = 'COLREASEGUROS'
	and ex.periodo_contable = p_periodo
	--and ex.fecha_cargue_fuente = p_fecha_cargue_fuente
	and ex.SAPCompanyCode = hc.Mapped_SAPCompanyCode
group by ex.ExtractID
	,ht.Mapped_SAPTransactionCode
	,hl.Mapped_SAPLedger
	,hc.Mapped_SAPCompanyCode
	,b.SAPDocumentDate --Utilice la fecha del sistema que figura en el nombre del archivo. YYYYMMDD 
	,b.SAPPostingDate --a menos que la fecha sea posterior al período de informe, de ser así, utilice la fecha de finalización del período. YYYYMMDD
	--,'YI' SAPDocumentType	--YI Aplica para todos los documentos automáticos 
	,b.mdcrcd
	,coalesce(hg2.Mapped_SAPGLAccount, hg3.Mapped_SAPGLAccount)
	,hs.Mapped_SAPBusinessArea
	,coalesce(pc1.mapped_sapprofitcenter, pc2.mapped_sapprofitcenter, pc3.mapped_sapprofitcenter, pc4.mapped_sapprofitcenter, pc5.mapped_sapprofitcenter, pc6.mapped_sapprofitcenter, pc7.mapped_sapprofitcenter, pc8.mapped_sapprofitcenter, pc9.mapped_sapprofitcenter)
	,coalesce(hcc1.Mapped_SAPCostCenter, hcc2.Mapped_SAPCostCenter)
	,coalesce(htp1.Mapped_SAPTradingPartner, htp2.Mapped_SAPTradingPartner, htp3.Mapped_SAPTradingPartner, htp4.Mapped_SAPTradingPartner, htp5.Mapped_SAPTradingPartner, '')
	,b.mddl1
	,coalesce(hrc1.Mapped_SAPRiCode, '')
	,hch.Mapped_SAPChannel
	,coalesce(hgc1.Mapped_SAPCountryGLAccount, hgc2.Mapped_SAPCountryGLAccount, hgc3.Mapped_SAPCountryGLAccount, hgc4.Mapped_SAPCountryGLAccount)
	,hcb.Mapped_SAPCodeBlock1
	,b.mdtcn
	,CAST(b.mdpek AS INTEGER)
	--
	,b.mdint
	,b.mdcnt
	,b.mdco
	,b.mdrc
	,b.mdsul
	,b.mdsuc
	,b.mdlt
	,b.mddct
	,b.mdobj
	,b.mdsct
	,b.mdnat
	,b.mdprt
	,b.mdmod
having sum(b.mdaag) <> 0
;


/*-------------------------------------------------------------------------------------------
3.Trae valores por defecto
-------------------------------------------------------------------------------------------*/
DELETE FROM ipa.dwh_reaseguros_valida;
insert into ipa.dwh_reaseguros_valida (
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
	,SAPRefKey3
	,SAPRefKey2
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
	,a.SAPRefKey3
	,a.SAPRefKey2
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
	,a.tipo_documento_contable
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
	on vd.SAPExtractName = 'COLReaseguros'
;

/*-------------------------------------------------------------------------------------------

-------------------------------------------------------------------------------------------*/
END;
$$;
