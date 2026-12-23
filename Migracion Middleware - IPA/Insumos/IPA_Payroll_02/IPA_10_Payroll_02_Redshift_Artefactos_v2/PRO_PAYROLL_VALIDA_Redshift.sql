-- ===================================================================================
-- HDI Seguros Colombia | Proyecto Middleware | IPA-10-2 Payroll
-- Migracion SQL Server a Amazon Redshift
-- Ingeniero: Wilson Casallas Castro | Proveedor/Outsourcing: Kibernum
-- Fecha: 2026-12-23 | Procedimiento: ipa.pro_payroll_valida
-- Base liberty, esquemas productivos.
-- Fuente: middleware.base_payroll_h (IPA-10-1); filtro por MDPEK y fecha del nombre
-- del archivo, no por fecha_cargue. Se conserva la fecha contable basada en MDCNT.
-- Se usa UPPER solo para extraer fecha del prefijo COPayroll (equivalencia con
-- REPLACE de SQL Server bajo collation case-insensitive).
-- TRUNCATE -> DELETE sin WHERE; cada CALL es atomico. No ejecutar en paralelo
-- con otros procesos que utilizan ipa.dwh_dia o las tablas de trabajo.
-- fecha_lectura: hora de Bogota sin asumir que la sesion esta en UTC.
-- Se preservan homologaciones de Payroll, valores por defecto y signo de MDAAG.
-- No se agrega agrupacion ni se modifica la granularidad original.
-- Verificar tipos y existencia de tablas en Redshift antes de ejecutar.
-- Adaptacion estatica; no ejecutado contra el cluster.
-- ===================================================================================

CREATE OR REPLACE PROCEDURE ipa.pro_payroll_valida(
    p_periodo INTEGER,
    p_fecha_cargue_fuente VARCHAR(20)
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_fecha_proceso TIMESTAMP;
BEGIN
    v_fecha_proceso := CONVERT_TIMEZONE(
        CURRENT_SETTING('timezone'), 'America/Bogota', GETDATE()
    );

/*-------------------------------------------------------------------------------------------
LIBERTY.IPA.PRO_PAYROLL_VALIDA

2025/03/13 HDI MAC
	Version inicial
-------------------------------------------------------------------------------------------*/

RAISE INFO 'IPA.PRO_PAYROLL_VALIDA % / %', p_periodo, p_fecha_cargue_fuente;

/*-------------------------------------------------------------------------------------------
2.Cargue data
-------------------------------------------------------------------------------------------*/
DELETE FROM ipa.dwh_valida_payroll;

insert into ipa.dwh_valida_payroll (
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
	,mdint
	,mdcnt
	,mdco
	,mdrc
	,mdsul
	,mdmcu
	,cuif
	,codigo_sap
	,concepto_sap
	,mdnat
	,texto
	,nombre_archivo
)
select 'COPayroll' SAPExtractName
	,ex.ExtractID
	,'' SAPTransactionCode
	,'' SAPLedger
	,b.mdco SAPCompanyCode
	,b.SAPDocumentDate -- Original: fecha contable MDCNT, formato YYYYMMDD 
	,b.SAPPostingDate -- Original: CASE de fecha de contabilizacion, conservado
	,'' SAPExchangeRate
	,'YI' SAPDocumentType
	,ex.ExtractID SAPReference
	,b.mdcrcd SAPCurrencyKey
	,'COPayroll' SAPDocumentHeaderText
	,'' SAPReversalReason
	,'' SAPReversalDate
	,hg.Mapped_SAPGLAccount SAPGLAccount
	,hc.Mapped_SAPBusinessArea SAPBusinessArea
	,'' SAPProfitCenter
	,hc.Mapped_SAPCostCenter SAPCostCenter
	,'' SAPTradingPartner
	,'' SAPTransactionType
	,CAST(b.SAPAmount AS VARCHAR(64)) SAPAmount
	,'' SAPAmountInLocalCurrency
	,'' SAPAmountInSecondLocalCurrency
	,'' SAPAmountInThirdLocalCurrency
	,'-1' SAPAssignmentNumber
	,b.texto SAPItemText
	,'' SAPTaxCode
	,'' SAPRICode
	,'' SAPUnderwritingYear
	,'' SAPAccidentYear
	,'' SAPRiskLocation
	,'' SAPCATCode
	,'' SAPASLOB
	,'' SAPMovementType
	,'' SAPCYPY
	,'' SAPRLOB
	,'' SAPChannel
	,b.cuif SAPCountryGLAccount
	,'' SAPCodeBlock1

	,v_fecha_proceso AS fecha_lectura
	,fecha_hora_archivo fecha_cargue_fuente

	,CAST(b.periodo_archivo AS INTEGER) periodo_contable
	--
	,b.mdint
	,b.mdcnt
	,b.mdco
	,b.mdrc
	,b.mdsul
	,b.mdmcu
	,b.cuif
	,b.codigo_sap
	,b.concepto_sap
	,b.mdnat
	,b.texto
	,b.nombre_archivo
from (
		select c.*
			,(CASE WHEN c.mdnat = 'H' THEN -1 ELSE 1 END) * CAST(c.mdaag AS NUMERIC(18,0)) SAPAmount
			,TO_CHAR(c.fecha_archivo, 'YYYYMMDD') SAPDocumentDate
			,case
				when CAST(c.periodo_archivo AS INTEGER) < CAST(c.mdpek AS INTEGER) --Seguridad Social
					then CAST(c.mdpek AS VARCHAR(6)) || '01'
				when CAST(TO_CHAR(c.fecha_archivo, 'YYYYMM') AS INTEGER) = CAST(c.mdpek AS INTEGER) 
					then TO_CHAR(c.fecha_archivo, 'YYYYMMDD')
				else TO_CHAR(DATEADD(day, -1, DATE_TRUNC('month', c.fecha_archivo)), 'YYYYMMDD')
			end SAPPostingDate
		from (
				select *
					,CAST(mdcnt AS DATE) fecha_archivo
					,LEFT(REPLACE(UPPER(nombre_archivo), 'COPAYROLL', ''), 8) || '_' || RIGHT(LEFT(REPLACE(UPPER(nombre_archivo), 'COPAYROLL', ''), 14), 6) fecha_hora_archivo
					,mdpek periodo_archivo

				from middleware.base_payroll_h
			) c
			where CAST(c.periodo_archivo AS INTEGER) = p_periodo 
			and c.fecha_hora_archivo = p_fecha_cargue_fuente
	) b
left join ipa.homologa_coa_gl_account_payroll hg
	on b.codigo_sap = hg.codigo_sap
	and b.mdnat = hg.mdnat
left join ipa.homologa_cost_center_payroll hc
	on b.mdrc = hc.mdrc
join ipa.secuencia_extract_id ex
	on ex.interfaz = 'COPAYROLL'
	and ex.periodo_contable = p_periodo
	and ex.fecha_cargue_fuente = p_fecha_cargue_fuente
	and ex.SAPCompanyCode = b.mdco
where b.SAPAmount <> 0;

/*-------------------------------------------------------------------------------------------
3.Trae valores por defecto
-------------------------------------------------------------------------------------------*/
DELETE FROM ipa.dwh_payroll_valida;

insert into ipa.dwh_payroll_valida (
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
	,mdint
	,mdcnt
	,mdco
	,mdrc
	,mdsul
	,mdmcu
	,cuif
	,codigo_sap
	,concepto_sap
	,mdnat
	,texto
	,nombre_archivo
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
		when COALESCE(cc.SAPBusinessArea, '-') = '' then ''
		when COALESCE(cc.SAPBusinessArea, '-') in ('O', 'R') and COALESCE(a.SAPBusinessArea, '') = '' then vd.SAPBusinessArea
		else a.SAPBusinessArea
	end SAPBusinessArea
	,case
		when COALESCE(cc.SAPProfitCenter, '-') = '' then ''
		when COALESCE(cc.SAPProfitCenter, '-') in ('O', 'R') and COALESCE(a.SAPProfitCenter, '') = '' then vd.SAPProfitCenter
		else a.SAPProfitCenter
	end SAPProfitCenter
	,case
		when COALESCE(cc.SAPCostCenter, '-') = '' then ''
		when COALESCE(cc.SAPCostCenter, '-') in ('O', 'R') and COALESCE(a.SAPCostCenter, '') = '' then vd.SAPCostCenter
		else a.SAPCostCenter
	end SAPCostCenter
	,case
		when COALESCE(cc.SAPTradingPartner, '-') = '' then ''
		when COALESCE(cc.SAPTradingPartner, '-') in ('O', 'R') and COALESCE(a.SAPTradingPartner, '') = '' then vd.SAPTradingPartner
		else a.SAPTradingPartner
	end SAPTradingPartner
	,case
		when COALESCE(cc.SAPTransactionType, '-') = '' then ''
		when COALESCE(cc.SAPTransactionType, '-') in ('O', 'R') and COALESCE(a.SAPTransactionType, '') = '' then vd.SAPTransactionType
		else a.SAPTransactionType
	end SAPTransactionType
	,a.SAPAmount
	,a.SAPAmountInLocalCurrency
	,a.SAPAmountInSecondLocalCurrency
	,a.SAPAmountInThirdLocalCurrency
	,case
		when COALESCE(cc.SAPAssignmentNumber, '-') = '' then ''
		when COALESCE(cc.SAPAssignmentNumber, '-') in ('O', 'R') and COALESCE(a.SAPAssignmentNumber, '') = '' then vd.SAPAssignmentNumber
		else a.SAPAssignmentNumber
	end SAPAssignmentNumber
	,a.SAPItemText
	,a.SAPTaxCode
	,case
		when COALESCE(cc.SAPRICode, '-') = '' then ''
		when COALESCE(cc.SAPRICode, '-') in ('O', 'R') and COALESCE(a.SAPRICode, '') = '' then vd.SAPRICode
		else a.SAPRICode
	end SAPRICode
	,case
		when COALESCE(cc.SAPUnderwritingYear, '-') = '' then ''
		when COALESCE(cc.SAPUnderwritingYear, '-') in ('O', 'R') and COALESCE(a.SAPUnderwritingYear, '') = '' then vd.SAPUnderwritingYear
		else a.SAPUnderwritingYear
	end SAPUnderwritingYear
	,case
		when COALESCE(cc.SAPAccidentYear, '-') = '' then ''
		when COALESCE(cc.SAPAccidentYear, '-') in ('O', 'R') and COALESCE(a.SAPAccidentYear, '') = '' then vd.SAPAccidentYear
		else a.SAPAccidentYear
	end SAPAccidentYear
	,case
		when COALESCE(cc.SAPRiskLocation, '-') = '' then ''
		when COALESCE(cc.SAPRiskLocation, '-') in ('O', 'R') and COALESCE(a.SAPRiskLocation, '') = '' then vd.SAPRiskLocation
		else a.SAPRiskLocation
	end SAPRiskLocation
	,case
		when COALESCE(cc.SAPCATCode, '-') = '' then ''
		when COALESCE(cc.SAPCATCode, '-') in ('O', 'R') and COALESCE(a.SAPCATCode, '') = '' then vd.SAPCATCode
		else a.SAPCATCode
	end SAPCATCode
	,case
		when COALESCE(cc.SAPASLOB, '-') = '' then ''
		when COALESCE(cc.SAPASLOB, '-') in ('O', 'R') and COALESCE(a.SAPASLOB, '') = '' then vd.SAPASLOB
		else a.SAPASLOB
	end SAPASLOB
	,case
		when COALESCE(cc.SAPMovementType, '-') = '' then ''
		when COALESCE(cc.SAPMovementType, '-') in ('O', 'R') and COALESCE(a.SAPMovementType, '') = '' then vd.SAPMovementType
		else a.SAPMovementType
	end SAPMovementType
	,case
		when COALESCE(cc.SAPCYPY, '-') = '' then ''
		when COALESCE(cc.SAPCYPY, '-') in ('O', 'R') and COALESCE(a.SAPCYPY, '') = '' then vd.SAPCYPY
		else a.SAPCYPY
	end SAPCYPY
	,case
		when COALESCE(cc.SAPRLOB, '-') = '' then ''
		when COALESCE(cc.SAPRLOB, '-') in ('O', 'R') and COALESCE(a.SAPRLOB, '') = '' then vd.SAPRLOB
		else a.SAPRLOB
	end SAPRLOB
	,case
		when COALESCE(cc.SAPChannel, '-') = '' then ''
		when COALESCE(cc.SAPChannel, '-') in ('O', 'R') and COALESCE(a.SAPChannel, '') = '' then vd.SAPChannel
		else a.SAPChannel
	end SAPChannel
	,case
		when COALESCE(cc.SAPCountryGLAccount, '-') = '' then ''
		when COALESCE(cc.SAPCountryGLAccount, '-') in ('O', 'R') and COALESCE(a.SAPCountryGLAccount, '') = '' then vd.SAPCountryGLAccount
		else a.SAPCountryGLAccount
	end SAPCountryGLAccount
	,case
		when COALESCE(cc.SAPCodeBlock1, '-') = '' then ''
		when COALESCE(cc.SAPCodeBlock1, '-') in ('O', 'R') and COALESCE(a.SAPCodeBlock1, '') = '' then vd.SAPCodeBlock1
		else a.SAPCodeBlock1
	end SAPCodeBlock1
	,a.fecha_lectura
	,a.fecha_cargue_fuente
	,a.periodo_contable
	--
	,a.mdint
	,a.mdcnt
	,a.mdco
	,a.mdrc
	,a.mdsul
	,a.mdmcu
	,a.cuif
	,a.codigo_sap
	,a.concepto_sap
	,a.mdnat
	,a.texto
	,a.nombre_archivo
from ipa.dwh_valida_payroll a
join ipa.homologa_campos_por_cuenta cc
	on a.SAPGLAccount = cc.SAPGLAccount
	and a.SAPCompanyCode = cc.SAPCompanyCode
join ipa.homologa_valores_default vd
	on vd.SAPExtractName = 'COPayroll'
;
END;
$$;
