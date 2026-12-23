
-------------------------------------------------------------------------------
-- 
-------------------------------------------------------------------------------
create   procedure IPA.PRO_PAYROLL
	@p_periodo int
	,@p_fecha_cargue_fuente varchar(20)
as
begin
/*-------------------------------------------------------------------------------------------
LIBERTY.IPA.PRO_PAYROLL

2025/01/29 HDI MAC
	Version inicial
2025/01/24 HDI MAC
    Agregar llamado a procedimiento de validación
2025/04/01 HDI MAC
    Validar HOMOLOGA_CAMPOS_POR_CUENTA y balance
2025/06/10 HDI MAC
	Agregar correos de error
-------------------------------------------------------------------------------------------*/

/*-------------------------------------------------------------------------------------------
1.1.Borrar datos existentes
-------------------------------------------------------------------------------------------*/
--declare @p_periodo int = 202411;declare @P_fecha_cargue_fuente varchar(20) = '20241108_101519'
print 'IPA.PRO_PAYROLL ' + convert(varchar, @p_periodo) + '/' + @p_fecha_cargue_fuente

delete a
from liberty.ipa.dwh_payroll_h a
where a.periodo_contable = @p_periodo
and a.fecha_cargue_fuente = @P_fecha_cargue_fuente

delete a
from liberty.ipa.secuencia_extract_id a
where a.interfaz = 'COPAYROLL'
and fecha_cargue_fuente = @p_fecha_cargue_fuente

/*-------------------------------------------------------------------------------------------
1.2.insertar registro(s) en la tabla de control
-------------------------------------------------------------------------------------------*/
--declare @p_periodo int = 202411;declare @p_fecha_cargue_fuente varchar(20) = '20241028_105608'
insert into liberty.ipa.secuencia_extract_id (
	interfaz
	,extractid
	,periodo_contable
	,fecha_cargue_fuente
	,SAPCompanyCode
)
select 'COPAYROLL' interfaz
	,replace(replace(replace(b.extractid, '-', ''), ':', ''), ' ', '_') extractid
	,@p_periodo periodo_contable
	,@p_fecha_cargue_fuente fecha_cargue_fuente
	,b.SAPCompanyCode
from (
	select row_number() over (order by b.SAPCompanyCode) - 1 row
		,b.SAPCompanyCode
		,convert(varchar, dateadd(s, row_number() over (order by b.SAPCompanyCode) - 1, convert(datetime, replace(left(@p_fecha_cargue_fuente, 11), '_', ' ') + ':' + left(right(@p_fecha_cargue_fuente, 4), 2) + ':' + right(@p_fecha_cargue_fuente, 2))), 120) extractid
	from (
			select distinct
				b.SAPCompanyCode
			from (
					select b.mdco SAPCompanyCode
						,b.mdpek periodo_contable
						,left(replace(b.nombre_archivo, 'COPAYROLL', ''), 8) + '_' + right(left(replace(b.nombre_archivo, 'COPAYROLL', ''), 14), 6) fecha_cargue_fuente --fecha_hora_archivo
					from liberty.middleware.base_payroll_h b
				) b
			where b.periodo_contable = @p_periodo
			and b.fecha_cargue_fuente = @p_fecha_cargue_fuente
		) b
	) b

/*-------------------------------------------------------------------------------------------
1.3.Quitar tildes de TEXT
-------------------------------------------------------------------------------------------*/
update b set texto = apoyo.fn_StripCharacters(b.texto, '^a-zA-Z0-9-()./*_ ')
from liberty.middleware.base_payroll_h b
where b.texto like '%[^a-zA-Z0-9-()./*_ ]%'

/*-------------------------------------------------------------------------------------------
2.Cargue data
-------------------------------------------------------------------------------------------*/
truncate table liberty.ipa.dwh_dia

insert into liberty.ipa.dwh_dia (
	SAPExtractName
	,ExtractID
	,SAPSequence
	,SAPRecordCount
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
)
select 'COPayroll' SAPExtractName
	,ex.ExtractID
	,row_number() over (partition by b.mdfcg + '_' + right('0' + b.mdhcg, 6), ex.ExtractID order by b.mdcrcd) - 1 SAPSequence
	,0 SAPRecordCount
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
2.1.Abortar el proceso si hay GLAccount vacio
-------------------------------------------------------------------------------------------*/
declare @email varchar(200) = (select parametro_texto from liberty.ifrs17.parametros where parametro = 'EMAIL VALIDACION IPA' )

if exists (select * from liberty.ipa.dwh_dia where sapglaccount is null)
begin
	exec apoyo.email_select 'select * from liberty.ipa.dwh_dia where sapglaccount is null', @email, 'ERROR IPA PAYROLL - GLAccount vacio', 'Hay registros con SAPGLACCOUNT Vacio'
	RAISERROR ('ERROR Hay SAPGLAccount vacios', 18, 1); 
	return
end

/*-------------------------------------------------------------------------------------------
2.2.Abortar el proceso si hay HOMOLOGA_CAMPOS_POR_CUENTA vacio
-------------------------------------------------------------------------------------------*/
select distinct 
	a.SAPGLAccount
	,a.SAPCompanyCode
into #error
from liberty.ipa.dwh_dia a
left join liberty.ipa.homologa_campos_por_cuenta cc
	on a.SAPGLAccount = cc.SAPGLAccount
	and a.SAPCompanyCode = cc.SAPCompanyCode
where cc.SAPGLAccount is null

if exists (select * from #error)
begin
	exec apoyo.email_select 'select * from #error', @email, 'ERROR IPA PAYROLL - Homologa Campos por Cuenta', 'Hay faltantes en la tabla Homologa Campos por Cuenta'
	RAISERROR ('ERROR Falta datos en HOMOLOGA_CAMPOS_POR_CUENTA', 18, 1); 
	return
end

/*-------------------------------------------------------------------------------------------
2.3.Abortar el proceso si la interfaz no esta balanceada
-------------------------------------------------------------------------------------------*/
if (select sum(cast(SAPAmount as numeric(18,0))) suma from liberty.ipa.dwh_dia) <> 0
begin
	exec apoyo.email_select 'select SAPGLACcount, format(sum(cast(SAPAmount as numeric(18,0))), ''C'') suma from liberty.ipa.dwh_dia group by SAPGLACcount', @email, 'ERROR IPA PAYROLL - Interfaz no balanceada', 'La Interfaz no esta balanceada'
	RAISERROR ('ERROR IPA.DWH_DIA no esta balanceado', 18, 1); 
	return
end

/*-------------------------------------------------------------------------------------------
3.Trae valores por defecto
-------------------------------------------------------------------------------------------*/
truncate table liberty.ipa.dwh_payroll_dia
;
insert into liberty.ipa.dwh_payroll_dia (
	SAPExtractName
	,ExtractID
	,SAPSequence
	,SAPRecordCount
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
)
select a.SAPExtractName
	,a.ExtractID
	,a.SAPSequence
	,(select count(1) from liberty.ipa.dwh_dia b where a.fecha_cargue_fuente = b.fecha_cargue_fuente  and a.extractid = b.extractid) SAPRecordCount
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
from liberty.ipa.dwh_dia a
join liberty.ipa.homologa_campos_por_cuenta cc
	on a.SAPGLAccount = cc.SAPGLAccount
	and a.SAPCompanyCode = cc.SAPCompanyCode
join liberty.ipa.homologa_valores_default vd
	on vd.SAPExtractName = 'COPayroll'
;

--select * from liberty.ipa.homologa_valores_default vd where vd.SAPExtractName = 'COPayroll'
--select * from liberty.ipa.dwh_produccion_dia order by convert(int, sapSequence)

/*-------------------------------------------------------------------------------------------
4.Registro datos historicos
-------------------------------------------------------------------------------------------*/
insert into liberty.ipa.dwh_payroll_h (
	SAPExtractName
	,ExtractID
	,SAPSequence
	,SAPRecordCount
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
)
select SAPExtractName
	,ExtractID
	,SAPSequence
	,SAPRecordCount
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
from liberty.ipa.dwh_payroll_dia

/*-------------------------------------------------------------------------------------------
5.Llamar procedimiento de validacion
-------------------------------------------------------------------------------------------*/
--declare @p_periodo int = 202502;declare @P_fecha_cargue_fuente varchar(20) = '20250228_174025'
exec ipa.pro_payroll_valida @p_periodo, @p_fecha_cargue_fuente 

/*-------------------------------------------------------------------------------------------

-------------------------------------------------------------------------------------------*/
end