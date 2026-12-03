
-------------------------------------------------------------------------------
-- 
-------------------------------------------------------------------------------
create   procedure IPA.PRO_SOBRECOMISIONES
	@p_periodo int
	,@p_fecha_cargue_fuente varchar(20)
as
begin
/*-------------------------------------------------------------------------------------------
LIBERTY.IPA.PRO_SOBRECOMISIONES

2025/01/28 HDI MAC
	Version inicial
2025/01/24 HDI MAC
    Agregar llamado a procedimiento de validación
2025/04/01 HDI MAC
    Validar HOMOLOGA_CAMPOS_POR_CUENTA y balance
2025/05/12 HDI MAC
	AITSSD-3057 Cambio de nombre COLGenerica a COLSobrecomisiones - SAP -IPA
2025/06/10 HDI MAC
	Agregar correos de error
2025/07/29 HDI MAC
    Garantizar que cuando hay mas de una ejecucion por mes, solo trae los datos de la ultima ejecucion
-------------------------------------------------------------------------------------------*/

/*-------------------------------------------------------------------------------------------
1.1.Borrar datos existentes
-------------------------------------------------------------------------------------------*/
--declare @p_periodo int = 202501;declare @P_fecha_cargue_fuente varchar(20) = '20241108_101519'
print 'IPA.PRO_SOBRECOMISIONES ' + convert(varchar, @p_periodo) + '/' + @p_fecha_cargue_fuente

delete a
from liberty.ipa.dwh_sobrecomisiones_h a
where a.periodo_contable = @p_periodo

delete a
from liberty.ipa.secuencia_extract_id a
where a.interfaz = 'COLSOBRECOMISIONES'
and a.periodo_contable = @p_periodo

/*-------------------------------------------------------------------------------------------
1.2.insertar registro(s) en la tabla de control
-------------------------------------------------------------------------------------------*/
--declare @p_periodo int = 202411;declare @p_fecha_cargue_fuente varchar(20) = '20241108_101519'
insert into liberty.ipa.secuencia_extract_id (
	interfaz
	,extractid
	,periodo_contable
	,fecha_cargue_fuente
	,SAPCompanyCode
)
select 'COLSOBRECOMISIONES' interfaz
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
				hc.Mapped_SAPCompanyCode SAPCompanyCode
			from liberty.middleware.dwh_sobrecomisiones_h b
			left join liberty.ipa.homologa_company hc
				on b.compania = hc.compania
			where b.periodo_contable = @p_periodo
			and format (b.fecha_ejecucion_dwh, 'yyyyMMdd_HHmmss')  = @p_fecha_cargue_fuente
		) b
	) b

/*-------------------------------------------------------------------------------------------
2.Cargue data
-------------------------------------------------------------------------------------------*/
--declare @p_periodo int = 202504;declare @p_fecha_cargue_fuente varchar(20) = '20250411_120939'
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
select 'COLSobrecomisiones' SAPExtractName --COLSobreComisiones
	,ex.ExtractID
	,row_number() over (partition by b.periodo_contable, ex.ExtractID order by b.SAPDocumentDate) - 1 SAPSequence
	,0 SAPRecordCount
	,ht.Mapped_SAPTransactionCode SAPTransactionCode
	,hl.Mapped_SAPLedger SAPLedger
	,hc.Mapped_SAPCompanyCode SAPCompanyCode
	,b.SAPDocumentDate --Utilice la fecha del sistema que figura en el nombre del archivo. YYYYMMDD 
	,b.SAPPostingDate --a menos que la fecha sea posterior al período de informe, de ser así, utilice la fecha de finalización del período. YYYYMMDD
	,'' SAPExchangeRate
	,'YI' SAPDocumentType
	,ex.ExtractID SAPReference
	,b.moneda SAPCurrencyKey
	,'COLSobrecomisiones' SAPDocumentHeaderText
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
		and format(b.fecha_ejecucion_dwh, 'yyyyMMdd_HHmmss') = @p_fecha_cargue_fuente --2025/07/28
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
having sum(cast(b.valor_apunte_absoluto as numeric(18,0))) <> 0
;

/*-------------------------------------------------------------------------------------------
2.1.Abortar el proceso si hay GLAccount vacio
-------------------------------------------------------------------------------------------*/
declare @email varchar(200) = (select parametro_texto from liberty.ifrs17.parametros where parametro = 'EMAIL VALIDACION IPA' )

if exists (select * from liberty.ipa.dwh_dia where sapglaccount is null)
begin
	exec apoyo.email_select 'select * from liberty.ipa.dwh_dia where sapglaccount is null', @email, 'ERROR IPA SOBRECOMISIONES - GLAccount vacio', 'Hay registros con SAPGLACCOUNT Vacio'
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
	exec apoyo.email_select 'select * from #error', @email, 'ERROR IPA SOBRECOMISIONES - Homologa Campos por Cuenta', 'Hay faltantes en la tabla Homologa Campos por Cuenta'
	RAISERROR ('ERROR Falta datos en HOMOLOGA_CAMPOS_POR_CUENTA', 18, 1); 
	return
end

/*-------------------------------------------------------------------------------------------
2.3.Abortar el proceso si la interfaz no esta balanceada
-------------------------------------------------------------------------------------------*/
if (select sum(cast(SAPAmount as numeric(18,0))) suma from liberty.ipa.dwh_dia) <> 0
begin
	exec apoyo.email_select 'select SAPGLACcount, format(sum(cast(SAPAmount as numeric(18,0))), ''C'') suma from liberty.ipa.dwh_dia group by SAPGLACcount', @email, 'ERROR IPA SOBRECOMISIONES - Interfaz no balanceada', 'La Interfaz no esta balanceada'
	RAISERROR ('ERROR IPA.DWH_DIA no esta balanceado', 18, 1); 
	return
end

/*-------------------------------------------------------------------------------------------
3.Trae valores por defecto
-------------------------------------------------------------------------------------------*/
truncate table liberty.ipa.dwh_sobrecomisiones_dia
;
insert into liberty.ipa.dwh_sobrecomisiones_dia (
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
	,(select count(1) from liberty.ipa.dwh_dia b where a.fecha_cargue_fuente = b.fecha_cargue_fuente and a.extractid = b.extractid) SAPRecordCount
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
	on vd.SAPExtractName = 'COLGenerica'
;

--select * from liberty.ipa.homologa_valores_default vd

/*-------------------------------------------------------------------------------------------
2.1.Abortar el proceso si hay GLAccount vacio
-------------------------------------------------------------------------------------------*/
if exists (select * from liberty.ipa.dwh_dia where sapglaccount is null)
begin
	 RAISERROR ('ERROR Hay SAPGLAccount vacios', 18, 1); 
	 return
end

/*-------------------------------------------------------------------------------------------
3.Registro datos historicos
-------------------------------------------------------------------------------------------*/
insert into liberty.ipa.dwh_sobrecomisiones_h (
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
from liberty.ipa.dwh_sobrecomisiones_dia

/*-------------------------------------------------------------------------------------------
5.Llamar procedimiento de validacion
-------------------------------------------------------------------------------------------*/
--declare @p_periodo int = 202502;declare @P_fecha_cargue_fuente varchar(20) = '20250205_095412'
exec ipa.pro_sobrecomisiones_valida @p_periodo, @p_fecha_cargue_fuente 

/*-------------------------------------------------------------------------------------------

-------------------------------------------------------------------------------------------*/
end