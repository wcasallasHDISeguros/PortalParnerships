
-------------------------------------------------------------------------------
-- 
-------------------------------------------------------------------------------
create   procedure IPA.PRO_PAYROLL_VALIDA
	@p_periodo int
	,@p_fecha_cargue_fuente varchar(20)
as
begin
/*-------------------------------------------------------------------------------------------
LIBERTY.IPA.PRO_PAYROLL_VALIDA

2025/03/13 HDI MAC
	Version inicial
-------------------------------------------------------------------------------------------*/

/*-------------------------------------------------------------------------------------------
1.Definir Periodo, Fecha Cargue Fuente y ExtractID
-------------------------------------------------------------------------------------------*/
--declare @p_periodo int = 202502;declare @P_fecha_cargue_fuente varchar(20) = '20250228_174025'
print 'IPA.PRO_PAYROLL_VALIDA ' + convert(varchar, @p_periodo) + '/' + @p_fecha_cargue_fuente

/*-------------------------------------------------------------------------------------------
2.Cargue data
-------------------------------------------------------------------------------------------*/
truncate table liberty.ipa.dwh_valida_payroll

insert into liberty.ipa.dwh_valida_payroll (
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
	,b.SAPDocumentDate --Utilice la fecha del sistema que figura en el nombre del archivo. YYYYMMDD 
	,b.SAPPostingDate --a menos que la fecha sea posterior al período de informe, de ser así, utilice la fecha de finalización del período. YYYYMMDD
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
	,b.SAPAmount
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
	--,format(fecha_cargue, 'yyyyMMdd HHmmss') fecha_cargue_fuente
	,fecha_hora_archivo fecha_cargue_fuente
	--,convert(int, b.mdpek) periodo_contable
	,convert(int, b.periodo_archivo) periodo_contable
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
			,iif(c.mdnat = 'H', -1, 1) * convert(numeric(18, 0), c.mdaag) SAPAmount
			,format(c.fecha_archivo, 'yyyyMMdd') SAPDocumentDate
			,case
				when c.periodo_archivo < c.mdpek --Seguridad Social
					then c.mdpek + '01'
				when year(c.fecha_archivo) * 100 + month(c.fecha_archivo) = convert(int, c.mdpek) 
					then format(c.fecha_archivo, 'yyyyMMdd')
				else year(dateadd(dd, -day(c.fecha_archivo), c.fecha_archivo)) * 10000 
					+ month(dateadd(dd, -day(c.fecha_archivo), c.fecha_archivo)) * 100 
					+ day(dateadd(dd, -day(c.fecha_archivo), c.fecha_archivo))
			end SAPPostingDate
		from (
				select *
					,convert(date, mdcnt) fecha_archivo
					,left(replace(nombre_archivo, 'COPAYROLL', ''), 8) + '_' + right(left(replace(nombre_archivo, 'COPAYROLL', ''), 14), 6) fecha_hora_archivo
					,mdpek periodo_archivo
				--select top 10 *
				from liberty.middleware.base_payroll_h
			) c
			where c.periodo_archivo = @p_periodo 
			and c.fecha_hora_archivo = @p_fecha_cargue_fuente
	) b
left join liberty.ipa.homologa_coa_gl_account_payroll hg
	on b.codigo_sap = hg.codigo_sap
	and b.mdnat = hg.mdnat
left join liberty.ipa.homologa_cost_center_payroll hc
	on b.mdrc = hc.mdrc
join liberty.ipa.secuencia_extract_id ex
	on ex.interfaz = 'COPAYROLL'
	and ex.periodo_contable = @p_periodo
	and ex.fecha_cargue_fuente = @p_fecha_cargue_fuente
	and ex.SAPCompanyCode = b.mdco
where b.SAPAmount <> 0

/*-------------------------------------------------------------------------------------------
3.Trae valores por defecto
-------------------------------------------------------------------------------------------*/
truncate table liberty.ipa.dwh_payroll_valida
;
insert into liberty.ipa.dwh_payroll_valida (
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
from liberty.ipa.dwh_valida_payroll a
join liberty.ipa.homologa_campos_por_cuenta cc
	on a.SAPGLAccount = cc.SAPGLAccount
	and a.SAPCompanyCode = cc.SAPCompanyCode
join liberty.ipa.homologa_valores_default vd
	on vd.SAPExtractName = 'COPayroll'
;

/*-------------------------------------------------------------------------------------------

-------------------------------------------------------------------------------------------*/
end