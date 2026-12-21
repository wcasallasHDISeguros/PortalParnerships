
-------------------------------------------------------------------------------
-- 
-------------------------------------------------------------------------------
create   procedure IPA.PRO_REASEGUROS
	@p_periodo int
	,@p_fecha_cargue_fuente varchar(20)
as
begin
/*-------------------------------------------------------------------------------------------
LIBERTY.IPA.PRO_REASEGUROS

2025/01/28 HDI MAC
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
print 'IPA.PRO_REASEGUROS ' + convert(varchar, @p_periodo) + '/' + @p_fecha_cargue_fuente

delete a
from liberty.ipa.dwh_reaseguros_h a
where a.periodo_contable = @p_periodo

delete a
from liberty.ipa.secuencia_extract_id a
where a.interfaz = 'COLREASEGUROS'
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
select 'COLREASEGUROS' interfaz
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
			from liberty.middleware.base_reaseguros_h b
			left join liberty.ipa.homologa_company_reaseguros hc
				on b.mdco = hc.compania
			where mdpek = @p_periodo
		) b
	) b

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
	,SAPRefKey3
	,SAPRefKey2
	,fecha_cargue_fuente
	,periodo_contable
)
--declare @v_extract_id int = 1
select 'COLReaseguros' SAPExtractName
	,ex.ExtractID
	,row_number() over (partition by convert(int, b.mdpek), ex.ExtractID order by b.SAPDocumentDate) - 1 SAPSequence
	,0 SAPRecordCount
	,ht.Mapped_SAPTransactionCode SAPTransactionCode
	,hl.Mapped_SAPLedger SAPLedger
	,hc.Mapped_SAPCompanyCode SAPCompanyCode
	,b.SAPDocumentDate --Utilice la fecha del sistema que figura en el nombre del archivo. YYYYMMDD 
	,b.SAPPostingDate --a menos que la fecha sea posterior al período de informe, de ser así, utilice la fecha de finalización del período. YYYYMMDD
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
	,sum(b.mdaag) SAPAmount
	,sum(b.mdaag) SAPAmountInLocalCurrency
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
	,format (getdate(), 'yyyyMMdd_HHmmss') fecha_cargue_fuente
	,convert(int, b.mdpek) periodo_contable
from (
		select b.*
			,b.mdrc ramo_contable
			,b.mdsul sucursal_prod --sucursal_contable tiene valores diferentes
			,b.mdprt ramo_prod
			,b.mdmod modalidad
			,year(getdate()) * 10000 + month(getdate()) * 100 + day(getdate()) SAPDocumentDate --Utilice la fecha del sistema que figura en el nombre del archivo. YYYYMMDD 
			,case
				when year(getdate()) * 100 + month(getdate()) = convert(int, b.mdpek) 
					then year(getdate()) * 10000 + month(getdate()) * 100 + day(getdate()) 
				else year(dateadd(dd, -day(getdate()), getdate())) * 10000 + month(dateadd(dd, -day(getdate()), getdate())) * 100 + day(dateadd(dd, -day(getdate()), getdate()))
			end SAPPostingDate --a menos que la fecha sea posterior al período de informe, de ser así, utilice la fecha de finalización del período. YYYYMMDD
		from (
				select mdrc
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
					,iif(mdnat = 'H', -1, 1) * convert(numeric(18, 0), mdaag) mdaag
					,mddl1
					,mdare
					,mdrea
					,convert(int, mdcon) mdcon
					,mdtco
					,mdtcn --numero_id
					,mdcen --codigo_entidad
				from liberty.middleware.base_reaseguros_h
				where mdpek = @p_periodo
			) b
	) b
left join liberty.ipa.homologa_ledger_reaseguros hl
	on b.mdlt = hl.libro
left join liberty.ipa.homologa_transaction_code ht
	on hl.Mapped_SAPLedger = ht.SAPLedger
left join liberty.ipa.homologa_company_reaseguros hc
	on b.mdco = hc.compania
--homologa_coa_gl_account
left join (select * from liberty.ipa.homologa_coa_gl_account_reaseguros where opcion = 2) hg2
	on b.mdco = hg2.compania
	and b.mdobj = hg2.cuenta_local
	and b.mdsct = hg2.subcuenta_local
left join (select * from liberty.ipa.homologa_coa_gl_account_reaseguros where opcion = 3) hg3
	on b.mdco = hg3.compania
	and b.mdobj = hg3.cuenta_local
--homologa_coa_country_gl_account
left join (select * from liberty.ipa.homologa_coa_country_gl_account_reaseguros where opcion = 1) hgc1
	on b.mdco = hgc1.compania
	and b.mdobj = hgc1.cuenta_local
	and b.mdsct = hgc1.subcuenta_local
left join (select * from liberty.ipa.homologa_coa_country_gl_account_reaseguros where opcion = 2) hgc2
	on b.mdco = hgc2.compania
	and b.mdobj = hgc2.cuenta_local
left join (select * from liberty.ipa.homologa_coa_country_gl_account_reaseguros where opcion =31) hgc3
	on b.mdobj = hgc3.cuenta_local
	and b.mdsct = hgc3.subcuenta_local
left join (select * from liberty.ipa.homologa_coa_country_gl_account_reaseguros where opcion =31) hgc4
	on b.mdobj = hgc4.cuenta_local
--
left join liberty.ipa.homologa_business_area_reaseguros hs
	on b.mdsul = hs.sucursal_contable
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
left join (select * from liberty.ipa.homologa_cost_center_reaseguros where opcion = 1) hcc1
	on b.mdmcu = hcc1.unidad_negocios
left join (select * from liberty.ipa.homologa_cost_center_reaseguros where opcion = 2) hcc2
	on hc.Mapped_SAPCompanyCode = hcc2.SAPCompanyCode
--
left join (select * from liberty.ipa.homologa_trading_partner_reaseguros where opcion = 1) htp1
	on b.mdlt= htp1.libro
	and b.mdcen = htp1.codigo_entidad
left join (select * from liberty.ipa.homologa_trading_partner_reaseguros where opcion = 2) htp2
	on b.mdlt= htp2.libro
	and b.mdare = convert(varchar, htp2.afiliado_reaseguros)
	and b.mdrea = htp2.codigo_reasegurador
	and b.mdcon = htp2.numero_contrato
left join (select * from liberty.ipa.homologa_trading_partner_reaseguros where opcion = 3) htp3
	on b.mdlt= htp3.libro
	and b.mdare = convert(varchar, htp3.afiliado_reaseguros)
	and b.mdrea = htp3.codigo_reasegurador
left join (select * from liberty.ipa.homologa_trading_partner_reaseguros where opcion = 4) htp4
	on b.mdlt= htp4.libro
	and b.mdrea = htp4.codigo_reasegurador
left join (select * from liberty.ipa.homologa_trading_partner_reaseguros where opcion = 5) htp5
	on b.mdlt= htp5.libro
	and b.mdare = convert(varchar, htp5.afiliado_reaseguros)
--
left join liberty.ipa.homologa_ri_code_reaseguros hrc1
	on b.mdtco = hrc1.tipo_contrato
left join liberty.ipa.homologa_channel_reaseguros hch
	on b.mdsul = hch.sucursal_contable
left join liberty.ipa.homologa_code_block_1_reaseguros hcb
	on b.mdobj = hcb.cuenta_local
	and b.mdsct = hcb.subcuenta_local
join liberty.ipa.secuencia_extract_id ex
	on ex.interfaz = 'COLREASEGUROS'
	and ex.periodo_contable = @p_periodo
	--and ex.fecha_cargue_fuente = @p_fecha_cargue_fuente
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
	,convert(int, b.mdpek)
	--,format (getdate(), 'yyyyMMdd_HHmmss')
having sum(b.mdaag) <> 0
;

/*-------------------------------------------------------------------------------------------
2.1.Abortar el proceso si hay GLAccount vacio
-------------------------------------------------------------------------------------------*/
declare @email varchar(200) = (select parametro_texto from liberty.ifrs17.parametros where parametro = 'EMAIL VALIDACION IPA' )

if exists (select * from liberty.ipa.dwh_dia where sapglaccount is null)
begin
	exec apoyo.email_select 'select * from liberty.ipa.dwh_dia where sapglaccount is null', @email, 'ERROR IPA REASEGUROS - GLAccount vacio', 'Hay registros con SAPGLACCOUNT Vacio'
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
	exec apoyo.email_select 'select * from #error', @email, 'ERROR IPA REASEGUROS - Homologa Campos por Cuenta', 'Hay faltantes en la tabla Homologa Campos por Cuenta'
	RAISERROR ('ERROR Falta datos en HOMOLOGA_CAMPOS_POR_CUENTA', 18, 1); 
	return
end

/*-------------------------------------------------------------------------------------------
2.3.Abortar el proceso si la interfaz no esta balanceada
-------------------------------------------------------------------------------------------*/
if (select sum(cast(SAPAmount as numeric(18,0))) suma from liberty.ipa.dwh_dia) <> 0
begin
	exec apoyo.email_select 'select SAPGLACcount, format(sum(cast(SAPAmount as numeric(18,0))), ''C'') suma from liberty.ipa.dwh_dia group by SAPGLACcount', @email, 'ERROR IPA REASEGUROS - Interfaz no balanceada', 'La Interfaz no esta balanceada'
	RAISERROR ('ERROR IPA.DWH_DIA no esta balanceado', 18, 1); 
	return
end

/*-------------------------------------------------------------------------------------------
3.Trae valores por defecto
-------------------------------------------------------------------------------------------*/
truncate table liberty.ipa.dwh_reaseguros_dia
;
insert into liberty.ipa.dwh_reaseguros_dia (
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
	,SAPRefKey3
	,SAPRefKey2
	,fecha_lectura
	,fecha_cargue_fuente
	,periodo_contable
)
select a.SAPExtractName
	,a.ExtractID
	,a.SAPSequence
	,(select count(1) from liberty.ipa.dwh_dia b where b.periodo_contable = a.periodo_contable and a.extractid = b.extractid) SAPRecordCount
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
	,a.SAPRefKey3
	,a.SAPRefKey2
	,a.fecha_lectura
	,a.fecha_cargue_fuente
	,a.periodo_contable
--select count(1)
from liberty.ipa.dwh_dia a
join liberty.ipa.homologa_campos_por_cuenta cc
	on a.SAPGLAccount = cc.SAPGLAccount
	and a.SAPCompanyCode = cc.SAPCompanyCode
join liberty.ipa.homologa_valores_default vd
	on vd.SAPExtractName = 'COLReaseguros'
;

--select * from liberty.ipa.homologa_valores_default vd
--select * from liberty.ipa.dwh_generica_dia order by convert(int, sapSequence)

/*-------------------------------------------------------------------------------------------
4.Registro datos historicos
-------------------------------------------------------------------------------------------*/
insert into liberty.ipa.dwh_reaseguros_h (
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
	,SAPRefKey3
	,SAPRefKey2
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
	,SAPRefKey3
	,SAPRefKey2
	,fecha_lectura
	,fecha_cargue_fuente
	,periodo_contable
from liberty.ipa.dwh_reaseguros_dia

/*-------------------------------------------------------------------------------------------
5.Llamar procedimiento de validacion
-------------------------------------------------------------------------------------------*/
--declare @p_periodo int = 202502;declare @P_fecha_cargue_fuente varchar(20) = '20250228_123456'
exec ipa.pro_reaseguros_valida @p_periodo, @p_fecha_cargue_fuente 

/*-------------------------------------------------------------------------------------------

-------------------------------------------------------------------------------------------*/
end