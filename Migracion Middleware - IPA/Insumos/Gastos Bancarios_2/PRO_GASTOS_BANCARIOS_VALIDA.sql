
-------------------------------------------------------------------------------
-- 
-------------------------------------------------------------------------------
create   procedure IPA.PRO_GASTOS_BANCARIOS_VALIDA
	@p_periodo int
	,@p_fecha_cargue_fuente varchar(20)
as
begin
/*-------------------------------------------------------------------------------------------
LIBERTY.IPA.PRO_GASTOS_BANCARIOS_VALIDA

2025/03/13 HDI MAC
	Version inicial
-------------------------------------------------------------------------------------------*/

/*-------------------------------------------------------------------------------------------
1.Definir Periodo, Fecha Cargue Fuente y ExtractID
-------------------------------------------------------------------------------------------*/
--declare @p_periodo int = 202502;declare @P_fecha_cargue_fuente varchar(20) = '20250228 155259'
print 'IPA.PRO_GASTOS_BANCARIOS_VALIDA ' + convert(varchar, @p_periodo) + '/' + @p_fecha_cargue_fuente

/*-------------------------------------------------------------------------------------------
2.Cargue data
-------------------------------------------------------------------------------------------*/
truncate table liberty.ipa.dwh_valida_gastos_bancarios

insert into liberty.ipa.dwh_valida_gastos_bancarios (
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
	,fecha_cargue_fuente
	,periodo_contable
	--
	,sociedad
	,posting_key
	,profit_center
	,business_area
	,ri_code
	,cost_center
	,channel
)
select 'COLGTOSBANCARIOS' SAPExtractName
	,ex.ExtractID
	,'' SAPTransactionCode
	,'' SAPLedger
	,hc.Mapped_SAPCompanyCode SAPCompanyCode
	,b.SAPDocumentDate
	,b.SAPPostingDate
	,'' SAPExchangeRate
	,'YI' SAPDocumentType
	,ex.ExtractID SAPReference
	,'COP' SAPCurrencyKey
	,'COLGTOSBANCARIOS' SAPDocumentHeaderText
	,'' SAPReversalReason
	,'' SAPReversalDate
	,isnull(hg.Mapped_SAPGLAccount, -1) SAPGLAccount
	,hs.Mapped_SAPBusinessArea SAPBusinessArea
	,pc.mapped_sapprofitcenter SAPProfitCenter
	,hcc.Mapped_SAPCostCenter SAPCostCenter
	,'' SAPTradingPartner
	,'' SAPTransactionType
	,b.SAPAmount
	,'' SAPAmountInLocalCurrency
	,'' SAPAmountInSecondLocalCurrency
	,'' SAPAmountInThirdLocalCurrency
	,'-1' SAPAssignmentNumber
	,b.text SAPItemText
	,'' SAPTaxCode
	,hrc.Mapped_SAPRiCode SAPRICode
	,'' SAPUnderwritingYear
	,'' SAPAccidentYear
	,'' SAPRiskLocation
	,'' SAPCATCode
	,'' SAPASLOB
	,'' SAPMovementType
	,'' SAPCYPY
	,'' SAPRLOB
	,hch.Mapped_SAPChannel SAPChannel
	,hgc.Mapped_SAPCountryGLAccount SAPCountryGLAccount
	,'' SAPCodeBlock1
	,b.reference_key_3 SAPRefKey3
	,b.assignment SAPRefKey2
	,b.fecha_hora_archivo fecha_cargue_fuente
	,b.periodo_contable
	--
	,b.sociedad
	,b.posting_key
	,b.profit_center
	,b.business_area
	,b.ri_code
	,b.cost_center
	,b.channel
from (
		select c.*
			,format(c.fecha_archivo, 'yyyyMMdd') SAPDocumentDate
			,case
				when year(c.fecha_archivo) * 100 + month(c.fecha_archivo) = c.periodo_contable
					then format(c.fecha_archivo, 'yyyyMMdd')
				else year(dateadd(dd, -day(c.fecha_archivo), c.fecha_archivo)) * 10000 
					+ month(dateadd(dd, -day(c.fecha_archivo), c.fecha_archivo)) * 100 
					+ day(dateadd(dd, -day(c.fecha_archivo), c.fecha_archivo))
			end SAPPostingDate --a menos que la fecha sea posterior al período de informe, de ser así, utilice la fecha de finalización del período. YYYYMMDD
		from (
				select *
					,iif(posting_key = '40', 1, -1) *  convert(numeric(18, 0), balanced) SAPAmount
					,convert(date, left(replace(nombre_archivo, 'COLGTOSBANCARIOS', ''), 8)) fecha_archivo
					,left(replace(nombre_archivo, 'COLGTOSBANCARIOS', ''), 8) + ' ' + right(left(replace(nombre_archivo, 'COLGTOSBANCARIOS', ''), 14), 6) fecha_hora_archivo
					,convert(int, format(dateadd(dd, -10, convert(date, left(replace(nombre_archivo, 'COLGTOSBANCARIOS', ''), 8))), 'yyyyMM')) periodo_contable
				--select top 10 *
				from liberty.middleware.base_gastos_bancarios_h
			) c
			where c.periodo_contable = @p_periodo 
			and c.fecha_hora_archivo = @p_fecha_cargue_fuente

	) b
left join liberty.ipa.homologa_company_gastos_bancarios hc
	on b.sociedad = hc.sociedad
left join liberty.ipa.homologa_coa_gl_account_gastos_bancarios hg
	on b.account = convert(varchar, hg.account)
left join liberty.ipa.homologa_coa_country_gl_account_gastos_bancarios hgc
	on b.country_gl_acc = hgc.country_gl_account
left join liberty.ipa.homologa_business_area_gastos_bancarios hs
	on b.business_area = hs.business_area
left join liberty.ipa.homologa_profit_center_gastos_bancarios pc
	on b.profit_center = pc.profit_center
left join liberty.ipa.homologa_cost_center_gastos_bancarios hcc
	on b.cost_center = hcc.cost_center
left join liberty.ipa.homologa_ri_code_gastos_bancarios hrc
	on b.ri_code = hrc.ri_code
left join liberty.ipa.homologa_channel_gastos_bancarios hch
	on b.channel = hch.channel
join liberty.ipa.secuencia_extract_id ex
	on ex.interfaz = 'COLGASTOSBANCARIOS'
	and ex.periodo_contable = @p_periodo
	and ex.fecha_cargue_fuente = @p_fecha_cargue_fuente
	and ex.SAPCompanyCode = hc.Mapped_SAPCompanyCode
where b.SAPAmount <> 0

/*-------------------------------------------------------------------------------------------
3.Trae valores por defecto
-------------------------------------------------------------------------------------------*/
truncate table liberty.ipa.dwh_gastos_bancarios_valida
;
insert into liberty.ipa.dwh_gastos_bancarios_valida (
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
	,sociedad
	,posting_key
	,profit_center
	,business_area
	,ri_code
	,cost_center
	,channel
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
	,case
		when isnull(a.SAPGLAccount, -1) = -1 then vd.SAPGLAccount
		else a.SAPGLAccount
	end SAPGLAccount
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
	,rtrim(a.SAPItemText) SAPItemText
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
	,rtrim(a.SAPRefKey3) SAPRefKey3
	,a.SAPRefKey2
	,a.fecha_lectura
	,a.fecha_cargue_fuente
	,a.periodo_contable
	--
	,a.sociedad
	,a.posting_key
	,a.profit_center
	,a.business_area
	,a.ri_code
	,a.cost_center
	,a.channel
from liberty.ipa.dwh_valida_gastos_bancarios a
left join liberty.ipa.homologa_campos_por_cuenta cc
	on a.SAPGLAccount = cc.SAPGLAccount
	and a.SAPCompanyCode = cc.SAPCompanyCode
left join liberty.ipa.homologa_valores_default vd
	on vd.SAPExtractName = 'COLGTOSBANCARIOS'
;

/*-------------------------------------------------------------------------------------------

-------------------------------------------------------------------------------------------*/
end