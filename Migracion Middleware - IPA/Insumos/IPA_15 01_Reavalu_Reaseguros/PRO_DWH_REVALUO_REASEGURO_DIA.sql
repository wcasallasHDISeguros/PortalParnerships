
-- =============================================
-- Autor: Mario Caycedo
--
-- Change History:
-- =============================================
--2026/05/19 HDI MAC
--  Versión Inicial 
--  CPEMEU-1013 Calculo data interfaz y data tecnico de Revaluo Reaseguros
--  El periodo que se procesa es el periodo que exista en la tabla "stg_liberty.middleware.reaseguro_iaxis"
--2026/06/05 HDI MAC
--  Traer todos los productos asociados a Dolares
--  Filtrar solo los contratos validos (ignorar el contrato "0")
--2026/08/27 HDI MAC
--  Abortar el proceso si no existe la tasa de fin de mes
--2026/09/02 HDI MAC
--  Revisar que no haya division por cero al insertar las tasas promedio
--2026/09/11 HDI MAC
--  CPEMEU-3601 Traer la información de los conceptos 
--     NUESPAGO: “Nuestro Pago Cuenta Corriente”
--     PAGOREC : “Pagos Recibidos Cuenta Corriente”, se reportan negativos a pesar de que Jenny los reporto positivos
--  En la inserción de Depositos como concepto "Depositos" se debe quitar la fuente "4.Intereses s/ reservas"
--  Se ajusta el query entregado para que no se filtre la informacion de contratos facultativos
--2026/10/13 HDI MAC
--  Para el calculo de TRM EMision uar VALOR_PESOS/VALOR_USD en lugar de la tasa promedio
--  Para Gastos XL se filtra la data del producto 800012
--2026/10/15 HDI JEM
--  Se agrego nueva condición para el calculo de valores en pesos de los conceptos Nuestro Pago y pagos recibido.
--  Pendiente: Validar si el JOIN se incluye el ramo
--2026/10/28 HDI JEM
--  Se modifica la manera en la cual se detalla a la interfaz contable usando las tablas:
--    liberty.middleware.reaseguro_iaxis
--    axis.detalle_contable_realiq
--
-- Ejemplo:
--  exec middleware.pro_dwh_revaluo_reaseguro_dia
CREATE   PROCEDURE [MIDDLEWARE].[PRO_DWH_REVALUO_REASEGURO_DIA] 
AS
BEGIN

/*-----------------------------------------------------------------------------------
0.Definir el periodo
-----------------------------------------------------------------------------------*/
declare @periodo int
declare @fecha_proceso date

select distinct 
	@periodo = a.mdpek
	,@fecha_proceso = dateadd(d, -1, dateadd(m, 1, convert(date, convert(varchar, a.mdpek * 100 + 1))))
from stg_liberty.middleware.reaseguro_iaxis a

/*-------------------------------------------------------------------------------------------
0.2.Abortar el proceso si no existe la TRM del ultimo dia del mes
-------------------------------------------------------------------------------------------*/
--declare @p_periodo int = 202607;declare @p_fecha_cargue_fuente varchar(20) = '20260701_132456'
--declare @fecha_proceso date
select @fecha_proceso = dateadd(d, -1, dateadd(m, 1, convert(date, convert(varchar, @periodo) + '01'))) -- Ultimo dia del periodo
declare @email varchar(200) = (select parametro_texto from liberty.ifrs17.parametros where parametro = 'EMAIL VALIDACION IPA' )

if not exists (select * from liberty.as400.eco_tipocambio where fcambio = @fecha_proceso)
begin
	--Abortar el proceso porque no existe la TRM de fin de mes
	exec apoyo.email_select 'select top 3 * from liberty.as400.eco_tipocambio order by fcambio desc', @email, 'ERROR IPA REVALUO CARTERA - No hay TRM de fin de mes', 'No hay TRM de fin de mes'
	RAISERROR ('No hay TRM de fin de mes', 18, 1); 
	return
end

/*===================================================================================
1.CALCULO TECNICO
===================================================================================*/

/*-----------------------------------------------------------------------------------
1.1.Ejecutar el script g:\archivos\_python\financiero\Revaluo_Reaseguros_Extrae_Tecnico.py
-----------------------------------------------------------------------------------*/

/*-----------------------------------------------------------------------------------
1.2.Traer data de contrato proporcional y facultativo
-----------------------------------------------------------------------------------*/
drop table if exists #data
;
create table #data (
	fuente varchar(50)
	,concepto varchar(50)
	,periodo_contable_analisis int
	,periodo_contable int
	,compania varchar(5)
	,ramo_contable int
	,ramo_prod varchar(10)
	,sucursal int
	,unidad_negocios varchar(10)
	,tipo_contrato varchar(2)
	,cod_reasegurador int
	,reasegurador varchar(100)
	,corredor int
	,contrato varchar(20)
	,poliza int
  ,valor numeric(34, 6)
  ,valor_pesos numeric(34, 2)
	,trm_emision numeric(34, 2)
)

--declare @periodo int = 202605
insert into #data (
	fuente
	,concepto
	,periodo_contable_analisis
	,periodo_contable
	,compania
	,ramo_contable
	,ramo_prod
	,sucursal
	,unidad_negocios
	,tipo_contrato
	,cod_reasegurador
	,reasegurador
	,corredor
	,contrato
	,poliza
  ,valor
  ,valor_pesos
	,trm_emision
)
select '2.Comisiones' fuente
	,'Cuenta corriente' concepto
	,@periodo periodo_contable_analisis
	,t.periodo_contable
	,t.compania
	,t.ramo_contable
	,t.ramo_prod
	,t.sucursal
	,right('0' + t.compania, 2)
    + right('00' + cast(t.ramo_contable as varchar(3)), 3) 
    + right('00' + cast(t.sucursal as varchar(3)), 3) as unidad_negocios
	,t.tipo_contrato
	,t.cod_reasegurador
	,t.reasegurador
	,t.corredor
	,t.contrato
	,t.poliza
	,t.icomisi valor
	,t.icomisi_moncon valor_pesos
	,iif(t.icomisi <> 0, t.icomisi_moncon / t.icomisi, 0) trm_emision
--select *
from liberty.financiero.revaluo_reaseguro_1_proporcional_facultativo t
where t.periodo_contable <= @periodo

union all

select '6.Reembolso reservas' fuente
	,'Depositos' concepto
	,@periodo periodo_contable_analisis
	,t.periodo_contable
	,t.compania
	,t.ramo_contable
	,t.ramo_prod
	,convert(int, right(t.unidad_negocios, 3)) sucursal
	,t.unidad_negocios
	,t.tipo_contrato
	,t.cod_reasegurador
	,t.reasegurador
	,t.corredor
	,t.contrato
	,t.poliza
	,-t.ireembolso valor
	,-t.ireembolso_moncon valor_pesos
	,iif(t.ireembolso <> 0, t.ireembolso_moncon / t.ireembolso, 0) trm_emision
from liberty.financiero.revaluo_reaseguro_3_reembolso t
where t.tipo_contrato = 'P'
and t.periodo_contable <= @periodo

union all

select '4.Intereses s/ reservas'  fuente
	,'Depositos' Concepto
	,@periodo periodo_contable_analisis
	,t.periodo_contable
	,t.compania
	,t.ramo_contable
	,t.ramo_prod
	,convert(int, right(t.unidad_negocios, 3)) sucursal
	,t.unidad_negocios
	,t.tipo_contrato
	,t.cod_reasegurador
	,t.reasegurador
	,t.corredor
	,t.contrato
	,t.poliza
	,-t.iinteres valor
	,-t.iinteres_moncon valor_pesos
	,iif(t.iinteres <> 0, t.iinteres_moncon / t.iinteres, 0) trm_emision
from liberty.financiero.revaluo_reaseguro_3_reembolso t
where t.tipo_contrato = 'P'
and t.periodo_contable <= @periodo

union all

select '5.Siniestros' fuente
	,'Cuenta corriente Siniestros' Concepto
	,@periodo periodo_contable_analisis
	,t.periodo_contable
	,t.compania
	,t.ramo_contable
	,t.ramo_prod
	,t.sucursal
	,right('0' + t.compania, 2)
    + right('00' + cast(t.ramo_contable as varchar(3)), 3) 
    + right('00' + cast(t.sucursal as varchar(3)), 3) as unidad_negocios
	,t.tipo_contrato
	,t.cod_reasegurador
	,t.reasegurador
	,t.corredor
	,t.contrato
	,t.poliza
	,t.icesion valor
	,t.icesion_moncon valor_pesos
	,iif(t.icesion <> 0, t.icesion_moncon / t.icesion, 0) trm_emision
from liberty.financiero.revaluo_reaseguro_4_siniestros t
where t.periodo_contable <= @periodo

union all

select '45.Impuesto Retefuente' fuente
	,'Cuenta corriente'  Concepto
	,@periodo periodo_contable_analisis
	,t.periodo_contable
	,t.compania
	,t.ramo_contable
	,t.ramo_prod
	,t.sucursal
	,right('0' + t.compania, 2) 
    + right('00' + cast(t.ramo_contable as varchar(3)), 3) 
    + right('00' + cast(t.sucursal as varchar(3)), 3) as unidad_negocios
	,t.tipo_contrato
	,t.cod_reasegurador
	,t.reasegurador
	,t.corredor
	,t.contrato
	,t.poliza
	,t.iretefu valor
	,t.iretefu_moncon valor_pesos
	,iif(t.iretefu <> 0, t.iretefu_moncon / t.iretefu, 0) trm_emision
from liberty.financiero.revaluo_reaseguro_1_proporcional_facultativo t
where t.periodo_contable <= @periodo

union all

select '3.Depositos' fuente
	,'Depositos' Concepto
	,@periodo periodo_contable_analisis
	,t.periodo_contable
	,t.compania
	,t.ramo_contable
	,t.ramo_prod
	,t.sucursal
	,right('0' + t.compania, 2) 
    + right('00' + cast(t.ramo_contable as varchar(3)), 3) 
    + right('00' + cast(t.sucursal as varchar(3)), 3) as unidad_negocios
	,t.tipo_contrato
	,t.cod_reasegurador
	,t.reasegurador
	,t.corredor
	,t.contrato
	,t.poliza
	,t.ireserva valor
	,t.ireserva_moncon valor_pesos
	,iif(t.ireserva <> 0, t.ireserva_moncon / t.ireserva, 0) trm_emision
from liberty.financiero.revaluo_reaseguro_1_proporcional_facultativo t
where t.periodo_contable <= @periodo

union all

select '7.Retención s/ intereses' fuente
	,'Cuenta corriente' Concepto
	,@periodo periodo_contable_analisis
	,t.periodo_contable
	,t.compania
	,t.ramo_contable
	,t.ramo_prod
	,convert(int, right(t.unidad_negocios, 3)) sucursal
	,t.unidad_negocios
	,t.tipo_contrato
	,t.cod_reasegurador
	,t.reasegurador
	,t.corredor
	,t.contrato
	,t.poliza
	,t.iretinteres valor
	,t.iretinteres_moncon valor_pesos
	,iif(t.iretinteres <> 0, t.iretinteres_moncon / t.iretinteres, 0) trm_emision
from liberty.financiero.revaluo_reaseguro_3_reembolso t
where t.tipo_contrato = 'P'
and t.periodo_contable <= @periodo

union all

select '1.Primas / 9.Primas anuladas' fuente
	,'Cuenta corriente' Concepto
	,@periodo periodo_contable_analisis
	,t.periodo_contable
	,t.compania
	,t.ramo_contable
	,t.ramo_prod
	,t.sucursal
	,right('0' + t.compania, 2) 
    + right('00' + cast(t.ramo_contable as varchar(3)), 3) 
    + right('00' + cast(t.sucursal as varchar(3)), 3) as unidad_negocios
	,t.tipo_contrato
	,t.cod_reasegurador
	,t.reasegurador
	,t.corredor
	,t.contrato
	,t.poliza
	,-t.icesion valor
	,-t.icesion_moncon valor_pesos
	,iif(t.icesion <> 0, t.icesion_moncon / t.icesion, 0) trm_emision
from liberty.financiero.revaluo_reaseguro_1_proporcional_facultativo t
where t.periodo_contable <= @periodo

/*---------------------------------------------------------------------------
1.3.Traer data de XL
---------------------------------------------------------------------------*/
drop table if exists #data_xl
;
create table #data_xl (
	concepto varchar(50)
	,periodo_contable_analisis int
	,periodo_contable int
	,cod_reasegurador int
	,reasegurador varchar(100)
	,ramo_prod varchar(20)
	,contrato varchar(20)
    ,valor numeric(34, 6)
    ,valor_pesos numeric(34, 2)
	,trm_emision numeric(34, 2)
)

--declare @periodo int = 202605
declare @sql varchar(4000) = '
truncate table #data_xl
;
insert into #data_xl (
	concepto
	,periodo_contable_analisis
	,periodo_contable
	,cod_reasegurador
	,reasegurador
	,ramo_prod
	,contrato
  ,valor
  ,valor_pesos
	,trm_emision
)
select *
from openquery(coiaxis, ''
		select ''''PAGOS_SIN_XL'''' concepto
			,@periodo periodo_contable_analisis
			,to_char(p.fcierre, ''''YYYYMM'''') periodo_contable
			,p.ccompani cod_reasegurador
			,c.tcompani reasegurador
			,a.sproduc ramo_prod
			,p.scontra contrato
			,sum(p.iliqrea) valor
			,sum(p.iliqrea_moncon) valor_pesos
			,(sum(p.iliqrea_moncon)/sum(iliqrea)) trm_emision 
		from axis.pagosreaxl p
		join axis.companias c
			on p.ccompani = c.ccompani

		join axis.agr_contratos ag
			on p.scontra = ag.scontra 
		join axis.codicontratos c 
			on c.scontra = ag.scontra
		join axis.productos a
			on a.cramo = ag.cramo
		where to_char(p.fcierre, ''''YYYYMM'''') between ''''202603'''' and ''''@periodo''''
		and a.sproduc not in (6006, 6008, 800012, 900804,900807)
		and a.cdivisa = 6
		and c.ctiprea = 3
		group by to_char(p.fcierre, ''''YYYYMM'''')
			,p.ccompani
			,c.tcompani
			,a.sproduc
			,p.scontra
	'') 
'
set @sql = replace(@sql, '@periodo', convert(varchar, @periodo))
exec (@sql)

--select * from #data_xl
/*---------------------------------------------------------------------------
1.3a.Traer data de los conceptos "Nuestro Pago Cuenta Corriente" y "Pagos Recibidos Cuenta Corriente"
---------------------------------------------------------------------------*/
drop table if exists #data_1
;
create table #data_1 (
	concepto varchar(50)
	,periodo_contable_analisis int
	,periodo_contable int
	,cod_reasegurador int
	,reasegurador varchar(100)
	,ramo_prod varchar(20)
	,corredor int
	,tipo_contrato varchar(2)
	,contrato int
  ,valor numeric(34, 6)
  ,valor_pesos numeric(34, 2)
	,trm_emision numeric(34, 2)
)

--declare @periodo int = 202605;declare @sql varchar(4000)
set @sql = '
truncate table #data_1
;
insert into #data_1 (
	concepto
	,periodo_contable_analisis
	,periodo_contable
	,cod_reasegurador
	,reasegurador
	,ramo_prod
	,corredor
	,tipo_contrato
	,contrato
  ,valor
  ,valor_pesos
	,trm_emision
)
select *
from openquery(coiaxis, ''
		select mm.concepto
			,@periodo periodo_contable_analisis
			,mm.periodo_contable
			,mm.ccompani cod_reasegurador
			,c.tcompani reasegurador
			,mm.sproduc ramo_prod
			,mm.ccorred corredor
			,case when mm.ctramo <> 5 then ''''P'''' else ''''F'''' end tipo_contrato
			,mm.scontra contrato
			,mm.valor
			,sq.valor_pesos
			,case when mm.valor <> 0 then sq.valor_pesos / mm.valor else 0 end trm_emision
		from (
				SELECT to_char(mm.fliquid, ''''yyyymm'''') periodo_contable
					,mm.scontra
					,mm.nversio
					,mm.ccompani
					,mm.ctramo
					,NVL(mm.ccorred,0) ccorred
					,NVL(mm.sproduc, 0) sproduc 
					,mm.ccompapr
					,mm.nnumliq 
					,case 
						when mm.cconcep = 10 and lq.ctipo = ''''P'''' then ''''Nuestro Pago Cuenta Corriente''''
						when mm.cconcep = 10 and lq.ctipo = ''''I'''' then ''''Pagos Recibidos Cuenta Corriente''''
						else ''''''''
					end concepto
					,sum(case
						when mm.cconcep = 10 and lq.ctipo = ''''P'''' then -mm.iimport
						when mm.cconcep = 10 and lq.ctipo = ''''I'''' then -mm.iimport
						else 0
					end) valor
					,sum(case
						when mm.cconcep = 10 and lq.ctipo = ''''P'''' then -mm.iimport_moncon
						when mm.cconcep = 10 and lq.ctipo = ''''I'''' then -mm.iimport_moncon
						else 0
					end) valor_pesos
				FROM axis.movctatecnica mm
					,axis.liquidaciones_rea lq
				WHERE mm.nnumliq = lq.nnumliq
				AND mm.cestado = 0
				AND to_char(mm.fliquid, ''''yyyymm'''') = ''''@periodo''''
				group by to_char(mm.fliquid, ''''yyyymm'''')
					,mm.scontra
					,mm.nversio
					,mm.ccompani
					,mm.ctramo
					,NVL(mm.ccorred,0)
					,NVL(mm.sproduc, 0)
					,mm.ccompapr
					,mm.nnumliq 
					,case 
						when mm.cconcep = 10 and lq.ctipo = ''''P'''' then ''''Nuestro Pago Cuenta Corriente''''
						when mm.cconcep = 10 and lq.ctipo = ''''I'''' then ''''Pagos Recibidos Cuenta Corriente''''
						else ''''''''
					end
			) mm
		join axis.companias c
			on mm.ccompani = c.ccompani
    join (
      select nnumliq
        , ctramo
        , scontra
        , ccompani
        , sum(case when tapunte = ''''D'''' then iimport_moncon else 0 end) - sum(case when tapunte = ''''H'''' then iimport_moncon else 0 end) valor_pesos
      from axis.detalle_contable_realiq 
      where cenlace = ''''IRAL''''
      and ccuenta like ''''235000%''''
      and ccuenta not in (''''235000.9999'''')
      group by nnumliq
        , ctramo
        , scontra
        , ccompani
    ) sq
      on mm.nnumliq = sq.nnumliq
      and mm.scontra = sq.scontra
      and mm.ccompani = sq.ccompani
		where mm.concepto is not null
    and mm.sproduc in (select sproduc from axis.productos a where a.sproduc not in (6006, 6008) and a.cdivisa = 6)
	'')
'
--print @sql
set @sql = replace(@sql, '@periodo', convert(varchar, @periodo))
exec (@sql)

/*---------------------------------------------------------------------------
1.7.Generar tecnico Proporcional y Facultativo
---------------------------------------------------------------------------*/
--declare @periodo int = 202605;declare @fecha_proceso date = '2026/05/31'
delete a
from liberty.financiero.revaluo_reaseguros a
where a.periodo_contable_analisis = @periodo
;
insert into liberty.financiero.revaluo_reaseguros (
	periodo_contable_analisis
	,periodo_contable
	,concepto
	,fuente
	,compania
	,ramo_contable
	,ramo_prod
	,sucursal
	,unidad_negocios
	,tipo_contrato
	,cod_reasegurador
	,reasegurador
	,corredor
	,contrato
	,poliza
	,cuenta_origen
  ,valor
  ,valor_pesos
	,fecha_revaluo
	,trm_cierre
	,trm_emision
	,saldo_revaluado
	,valor_revaluo
	,fecha_insercion
)
--Inserto todo como Cuenta Corriente
select @periodo periodo_contable_analisis
	,a.periodo_contable
	,case
		when a.concepto = 'Depositos' then 'Cuenta Corriente'
		else a.concepto
	end concepto --2026/05/11
	,a.fuente
	,a.compania
	,a.ramo_contable
	,a.ramo_prod
	,a.sucursal
	,a.unidad_negocios
	,a.tipo_contrato
	,a.cod_reasegurador
	,a.reasegurador
	,a.corredor
	,a.contrato
	,a.poliza
	,235000 cuenta_origen
  ,a.valor 
  ,a.valor_pesos
	,@fecha_proceso fecha_revaluo
	,round(cf.itasa, 2) trm_cierre
	,a.trm_emision
	,iif(a.trm_emision = 0, 0, a.valor_pesos / a.trm_emision * cf.itasa) saldo_revaluado
	,iif(a.trm_emision = 0, 0, a.valor_pesos / a.trm_emision * cf.itasa - a.valor_pesos) valor_revaluo
	,getdate() fecha_insercion
--select top 100 *
from #data a
left join liberty.as400.eco_tipocambio cf
	on convert(date, cf.fcambio) = @fecha_proceso
where a.periodo_contable_analisis = @periodo
union all
--Inserto solo depositos, quitando "4.Intereses s/ reservas"
select @periodo periodo_contable_analisis
	,a.periodo_contable
	,a.concepto
	,a.fuente
	,a.compania
	,a.ramo_contable
	,a.ramo_prod
	,a.sucursal
	,a.unidad_negocios
	,a.tipo_contrato
	,a.cod_reasegurador
	,a.reasegurador
	,a.corredor
	,a.contrato
	,a.poliza
	,264005 cuenta_origen
  ,-a.valor
  ,-a.valor_pesos
	,@fecha_proceso fecha_revaluo
	,cf.itasa trm_cierre
	,a.trm_emision
	,iif(a.trm_emision = 0, 0, -(a.valor_pesos / a.trm_emision) * cf.itasa) saldo_revaluado
	,iif(a.trm_emision = 0, 0, -(a.valor_pesos / a.trm_emision * cf.itasa - a.valor_pesos)) valor_revaluo
	,getdate() fecha_insercion
from #data a
left join liberty.as400.eco_tipocambio cf
	on convert(date, cf.fcambio) = @fecha_proceso
where a.concepto = 'Depositos'
and a.fuente <> '4.Intereses s/ reservas'
and a.periodo_contable_analisis = @periodo
;

/*---------------------------------------------------------------------------
1.8.Traer data de XL
---------------------------------------------------------------------------*/
--declare @periodo int = 202604;declare @fecha_proceso date = '2026/04/30'
insert into liberty.financiero.revaluo_reaseguros (
	periodo_contable_analisis
	,periodo_contable
	,concepto
	,compania
	,ramo_contable
	,ramo_prod
	,sucursal
	,unidad_negocios
	,tipo_contrato
	,cod_reasegurador
	,reasegurador
	,corredor
	,contrato
	,poliza
	,cuenta_origen
  ,valor
  ,valor_pesos
	,fecha_revaluo
	,trm_cierre
	,trm_emision
	,saldo_revaluado
	,valor_revaluo
	,fecha_insercion
)
select @periodo periodo_contable_analisis
	,a.periodo_contable
	,a.concepto
	,null compañia
	,null ramo_contable
	,a.ramo_prod
	,null sucursal
	,null unidad_negocios
	,'XL' tipo_contrato
	,a.cod_reasegurador
	,a.reasegurador
	,null corredor
	,a.contrato
	,null poliza
	,'235000' cuenta_origen
  ,a.valor
  ,a.valor_pesos
	,@fecha_proceso fecha_revaluo
	,cf.itasa trm_cierre
	,a.trm_emision
	,a.valor_pesos / a.trm_emision * cf.itasa saldo_revaluado
	,a.valor_pesos / a.trm_emision * cf.itasa - a.valor_pesos valor_revaluo
	,getdate() fecha_insercion
from #data_xl a
/*join liberty.financiero.tasas_promedio_revaluo_reaseguros t
	on t.periodo_contable = a.periodo_contable
	and t.concepto ='XL'*/
left join liberty.as400.eco_tipocambio cf
	on convert(date, cf.fcambio) = @fecha_proceso
;

/*---------------------------------------------------------------------------
1.9.Traer data de "Nuestro Pago Cuenta Corriente" y "Pagos Recibidos Cuenta Corriente"
---------------------------------------------------------------------------*/
--declare @periodo int = 202605;declare @fecha_proceso date = '2026/05/31'
insert into liberty.financiero.revaluo_reaseguros (
	periodo_contable_analisis
	,periodo_contable
	,concepto
	,compania
	,ramo_contable
	,ramo_prod
	,sucursal
	,unidad_negocios
	,tipo_contrato
	,cod_reasegurador
	,reasegurador
	,corredor
	,contrato
	,poliza
	,cuenta_origen
  ,valor
  ,valor_pesos
	,fecha_revaluo
	,trm_cierre
	,trm_emision
	,saldo_revaluado
	,valor_revaluo
	,fecha_insercion
) 
select a.periodo_contable_analisis
	,a.periodo_contable
	,a.concepto
	,null compañia
	,null ramo_contable
	,a.ramo_prod
	,null sucursal
	,null unidad_negocios
	,a.tipo_contrato
	,a.cod_reasegurador
	,a.reasegurador
	,a.corredor
	,a.contrato contrato
	,null poliza
	,'235000' cuenta_origen
  ,a.valor
  ,a.valor_pesos
	,@fecha_proceso fecha_revaluo
	,cf.itasa trm_cierre
	--,t.trm_emision
	,a.trm_emision
	,a.valor_pesos / a.trm_emision * cf.itasa saldo_revaluado
	,a.valor_pesos / a.trm_emision * cf.itasa - a.valor_pesos valor_revaluo
	,getdate() fecha_insercion
from #data_1 a
left join liberty.as400.eco_tipocambio cf
	on convert(date, cf.fcambio) = @fecha_proceso
;

/*===================================================================================
2.CALCULO INTERFAZ
===================================================================================*/

/*-----------------------------------------------------------------------------------
2.1.Extracción de datos de IAXIS
    Se hace en el procedimiento MIDDLEWARE.PRO_DWH_REASEGURO_DIA, que se ejecuta en la
	  etl MAC1_SSIS\IPA - 07 Reaseguro middleware 1 validacion.dtsx
-----------------------------------------------------------------------------------*/
--insert into stg_liberty.middleware.reaseguro_iaxis

------------------------------------------------------------------------------------------
  --** Se consolida el tecnico por llave
  --** Se crea una llave de cuenta por los campos cuenta_origen, concepto y tipo_contrato.
  --select * from #tec_rea
------------------------------------------------------------------------------------------
if object_id ('tempdb..#tec_rea') is not null
  drop table #tec_rea;

select periodo_contable_analisis
  , cuenta_origen
  , concepto
  --, ramo_prod
  --, contrato
  --, cod_reasegurador
  , tipo_contrato
  , case
      when cuenta_origen = '235000' and concepto = 'Cuenta Corriente' and tipo_contrato = 'P' then 1
      when cuenta_origen = '235000' and concepto = 'Cuenta Corriente' and tipo_contrato = 'F' then 2
      when cuenta_origen = '235000' and concepto = 'Cuenta corriente Siniestros' and tipo_contrato = 'P' then 3
      when cuenta_origen = '235000' and concepto = 'Cuenta corriente Siniestros' and tipo_contrato = 'F' then 4
      when cuenta_origen = '264005' and concepto = 'Depositos' and tipo_contrato = 'P' then 5
      when cuenta_origen = '264005' and concepto = 'Depositos' and tipo_contrato = 'F' then 6
      when cuenta_origen = '235000' and concepto = 'PAGOS_SIN_XL' and tipo_contrato = 'XL' then 7
      when cuenta_origen = '235000' and concepto = 'Nuestro Pago Cuenta Corriente' and tipo_contrato = 'P' then 8
      when cuenta_origen = '235000' and concepto = 'Pagos Recibidos Cuenta Corriente' and tipo_contrato = 'P' then 9
      when cuenta_origen = '235000' and concepto = 'Nuestro Pago Cuenta Corriente' and tipo_contrato = 'F' then 10
      when cuenta_origen = '235000' and concepto = 'Pagos Recibidos Cuenta Corriente' and tipo_contrato = 'F' then 11
      else 99
    end as llave
  , sum(valor_revaluo) as valor_revaluo
into #tec_rea
from liberty.financiero.revaluo_reaseguros
where periodo_contable_analisis = @periodo
group by periodo_contable_analisis
  , cuenta_origen
  , concepto
  --, ramo_prod
  --, contrato
  --, cod_reasegurador
  , tipo_contrato
  , case
      when cuenta_origen = '235000' and concepto = 'Cuenta Corriente' and tipo_contrato = 'P' then 1
      when cuenta_origen = '235000' and concepto = 'Cuenta Corriente' and tipo_contrato = 'F' then 2
      when cuenta_origen = '235000' and concepto = 'Cuenta corriente Siniestros' and tipo_contrato = 'P' then 3
      when cuenta_origen = '235000' and concepto = 'Cuenta corriente Siniestros' and tipo_contrato = 'F' then 4
      when cuenta_origen = '264005' and concepto = 'Depositos' and tipo_contrato = 'P' then 5
      when cuenta_origen = '264005' and concepto = 'Depositos' and tipo_contrato = 'F' then 6
      when cuenta_origen = '235000' and concepto = 'PAGOS_SIN_XL' and tipo_contrato = 'XL' then 7
      when cuenta_origen = '235000' and concepto = 'Nuestro Pago Cuenta Corriente' and tipo_contrato = 'P' then 8
      when cuenta_origen = '235000' and concepto = 'Pagos Recibidos Cuenta Corriente' and tipo_contrato = 'P' then 9
      when cuenta_origen = '235000' and concepto = 'Nuestro Pago Cuenta Corriente' and tipo_contrato = 'F' then 10
      when cuenta_origen = '235000' and concepto = 'Pagos Recibidos Cuenta Corriente' and tipo_contrato = 'F' then 11
      else 99
    end
having sum(valor_revaluo) <> 0
;

------------------------------------------------------------------------------------------
  --** Se consolida la contabilidad de reaseguros desde que inicio el proceso.
  --** Se construye la misma llave de cuenta por los campos cuenta_origen, concepto y tipo_contrato.
  --select * from #cont_rea order by mdaag
------------------------------------------------------------------------------------------
if object_id ('tempdb..#cont_rea') is not null
  drop table #cont_rea;
select 0 as mdrc --a.mdrc
  --, isnull(a.mdsul, a.mdsuc) as mdsul
  --, a.mdsuc
  , 10 as mdsul -- businessarea default
  , 10 as mdsuc -- businessarea default
  , null as mdprt
  , a.mdss
  , @periodo as mdpek
  , a.mdlt
  , a.mdco
  , a.mdobj
  , case 
      when mdobj = '235000' and mdsct <> '0108' and mdtco = 1 then '0102'
      when mdobj = '235000' and mdsct <> '0208' and mdtco = 5 then '0202'
      when mdobj = '235000' and mdsct = '0108' and mdtco = 1 then '0108'
      when mdobj = '235000' and mdsct = '0208' and mdtco = 5 then '0208'
      when mdobj = '264005' and mdtco = 1 then '0102'
      when mdobj = '264005' and mdtco = 5 then '0202'
      when mdobj = '235000' and mdsct = '0404' then '0404'
      else '999'
    end as mdsct
  , a.mdmcu
  , a.mdcrcd
  --, a.mdare
  , a.mdrea
  , null mdcon
  , a.mdtco
  , sum(iif(mdnat = 'H', -1, 1) * convert(numeric(18, 0), mdaag)) as mdaag
  , case
      when mdobj = '235000' and mdsct <> '0108' and mdtco = 1 then 1
      when mdobj = '235000' and mdsct <> '0208' and mdtco = 5 then 2
      when mdobj = '235000' and mdsct = '0108' and mdtco = 1 then 3
      when mdobj = '235000' and mdsct = '0208' and mdtco = 5 then 4
      when mdobj = '264005' and mdtco = 1 then 5
      when mdobj = '264005' and mdtco = 5 then 6
      when mdobj = '235000' and mdsct = '0404' then 7
      else 99
    end as llave
  , null mdmod
  , null mdtmp
  , null mdtcn
  , null mdcen
into #cont_rea
from liberty.middleware.reaseguro_iaxis a
where mdpek between 202603 and @periodo
and mdprt in (select distinct ramo_prod from liberty.financiero.revaluo_reaseguros where periodo_contable_analisis = @periodo)
and mddct = 'YI' 
and case
      when mdobj = '235000' and mdsct <> '0108' and mdtco = 1 then 1
      when mdobj = '235000' and mdsct <> '0208' and mdtco = 5 then 2
      when mdobj = '235000' and mdsct = '0108' and mdtco = 1 then 3
      when mdobj = '235000' and mdsct = '0208' and mdtco = 5 then 4
      when mdobj = '264005' and mdtco = 1 then 5
      when mdobj = '264005' and mdtco = 5 then 6
      when mdobj = '235000' and mdsct = '0404' then 7
      else 99
    end <> 99
group by /*a.mdrc
  , a.mdsul
  , a.mdsuc
  , */
  a.mdss
  , a.mdlt
  , a.mdco
  , a.mdobj
  , case 
      when mdobj = '235000' and mdsct <> '0108' and mdtco = 1 then '0102'
      when mdobj = '235000' and mdsct <> '0208' and mdtco = 5 then '0202'
      when mdobj = '235000' and mdsct = '0108' and mdtco = 1 then '0108'
      when mdobj = '235000' and mdsct = '0208' and mdtco = 5 then '0208'
      when mdobj = '264005' and mdtco = 1 then '0102'
      when mdobj = '264005' and mdtco = 5 then '0202'
      when mdobj = '235000' and mdsct = '0404' then '0404'
      else '999'
    end
  , a.mdmcu
  , a.mdcrcd
  , a.mdrea
  , a.mdtco
  , case
      when mdobj = '235000' and mdsct <> '0108' and mdtco = 1 then 1
      when mdobj = '235000' and mdsct <> '0208' and mdtco = 5 then 2
      when mdobj = '235000' and mdsct = '0108' and mdtco = 1 then 3
      when mdobj = '235000' and mdsct = '0208' and mdtco = 5 then 4
      when mdobj = '264005' and mdtco = 1 then 5
      when mdobj = '264005' and mdtco = 5 then 6
      when mdobj = '235000' and mdsct = '0404' then 7
      else 99
    end
having sum(iif(mdnat = 'H', -1, 1) * convert(numeric(18, 0), mdaag)) <> 0
;

------------------------------------------------------------------------------------------
  --** Extraccion detalle_contable_realiq
  --** De este origen se extrae el detalle de nuestro pago y pagos recibidos
  --select * from #cont_rea_np_pg
------------------------------------------------------------------------------------------
if object_id ('tempdb..#cont_rea_np_pg') is not null
  drop table #cont_rea_np_pg;

create table #cont_rea_np_pg (
	mdrc int
	, mdsul int
	, mdsuc int
	, mdco int
	, mdobj varchar(10)
	, mdsct varchar(10)
	, mdtco int
  , mdpek int
	, mdaag numeric(18,0)
	, llave int
);

    --, a.ccompani as mdare
    --, a.ccompani
set @sql = '
insert into #cont_rea_np_pg
select mdrc, mdsul, mdsuc, mdco, mdobj, mdsct, mdtco, mdpek, mdaag, llave
from openquery(coiaxis, ''
  select a.ramo_contable as mdrc
    , a.sucursal as mdsul
    , a.sucursal as mdsuc
    , a.compania as mdco
    , ''''235000'''' as mdobj
    , ''''0101'''' as mdsct
    , a.ctramo as mdtco
    , b.mdpek
    , sum(iapunte) as mdaag
    , case 
        when b.ctipo = ''''P'''' and a.ctramo = 1 then 8
        when b.ctipo = ''''I'''' and a.ctramo = 1 then 9
        when b.ctipo = ''''P'''' and a.ctramo = 5 then 10
        when b.ctipo = ''''I'''' and a.ctramo = 5 then 11
        else 99
      end as llave
  from axis.detalle_contable_realiq a
  inner join (
    select distinct a.nnumliq, a.scontra, a.sproduc, a.ccompani, b.ctipo, to_char(a.fliquid, ''''yyyymm'''') as mdpek
    from axis.movctatecnica a
    inner join axis.liquidaciones_rea b
      on a.nnumliq = b.nnumliq
    where a.cestado = 0
    and a.cconcep = 10
    and b.ctipo in (''''P'''', ''''I'''')
    and to_char(a.fliquid, ''''yyyymm'''') = ''''@periodo''''
  ) b
    on a.nnumliq = b.nnumliq
    and a.scontra = b.scontra
    and a.ccompani = b.ccompani
  group by a.compania
    , a.ramo_contable
    , a.sucursal
    , a.ctramo
    , b.mdpek
    , case 
        when b.ctipo = ''''P'''' and a.ctramo = 1 then 8
        when b.ctipo = ''''I'''' and a.ctramo = 1 then 9
        when b.ctipo = ''''P'''' and a.ctramo = 5 then 10
        when b.ctipo = ''''I'''' and a.ctramo = 5 then 11
        else 99
      end	'')
'

set @sql = replace(@sql, '@periodo', convert(varchar, @periodo))
exec (@sql)
;

------------------------------------------------------------------------------------------
  --** Consolidacion de bases contables
  --select * from #cont_rea_consolidado
------------------------------------------------------------------------------------------
if object_id ('tempdb..#cont_rea_consolidado') is not null
  drop table #cont_rea_consolidado;

select mdrc, mdsul, mdsuc, mdprt, mdmod, mdss, mdpek, mdlt
  , mdco, mdobj, mdsct, mdtmp, mdmcu, mdcrcd, mdrea
  , mdcon, mdtco, mdtcn, mdcen, mdaag, llave
into #cont_rea_consolidado
from (
  select mdrc
    , mdsul
    , mdsuc
    , mdprt
    , mdmod
    , mdss
    , mdpek
    , mdlt
    , mdco
    , mdobj
    , mdsct
    , mdtmp
    , right('0' + mdco, 2)
      + right('00' + cast(mdrc as varchar(3)), 3) 
      + right('00' + cast(mdsul as varchar(3)), 3) mdmcu
    , mdcrcd
    , mdrea
    , mdcon
    , mdtco
    , mdtcn
    , mdcen
    , mdaag
    , llave 
  from #cont_rea
  union all
  select mdrc
    , mdsul
    , mdsuc
    , null mdprt
    , null mdmod
    , 'NCREA' mdss
    , mdpek
    , 'AL' mdlt
    , mdco
    , mdobj
    , mdsct
    , null mdtmp
    , right('0' + mdco, 2)
      + right('00' + cast(mdrc as varchar(3)), 3) 
      + right('00' + cast(mdsul as varchar(3)), 3) mdmcu
    , 'COP' mdcrcd
    , null mdrea
    , null mdcon
    , mdtco
    , null mdtcn
    , null mdcen
    , mdaag
    , llave
  from #cont_rea_np_pg
  ) a

------------------------------------------------------------------------------------------
  --** Se realiza el reparto proporcional del revaluo que se encuentra en el Tecnico entre el detalle de la contabilidad.
  --select * from #ponderado_revaluo
  --select * from #cont_rea_consolidado
------------------------------------------------------------------------------------------
if object_id ('tempdb..#ponderado_revaluo') is not null
  drop table #ponderado_revaluo;

with base as (
  select c.*
    , a.valor_revaluo
    , b.mdaag as mdaag_consolidado
    , a.llave as llave_tecnico
    , case 
        when isnull(b.mdaag, 0) = 0 then null
        else cast(c.mdaag as decimal(38,4)) / cast(b.mdaag as decimal(38,4))
      end as peso
  from #tec_rea a
  left outer join (
    select mdprt, mdcon, llave
      , sum(mdaag) as mdaag
    from #cont_rea_consolidado
    group by mdprt, mdcon, llave
  ) b
    on a.llave = b.llave
  left outer join #cont_rea_consolidado c
    on b.llave = c.llave
)
, repartido as (
  select base.*
    , round(peso * valor_revaluo, 0) as revaluo_redondeado
    , round(max(valor_revaluo) 
        over (partition by llave_tecnico), 0) as total_grupo
    , sum(round(peso * valor_revaluo, 0)) 
        over (partition by llave_tecnico) as suma_redondeada_grupo
    , row_number() 
        over (partition by llave_tecnico order by peso desc, mdrc, mdsuc, mdsct) as rn
  from base
)
select r.mdrc
  , r.mdsul
  , r.mdsuc
  , r.mdprt
  , r.mdmod
  , r.mdss
  , r.mdpek
  , r.mdlt
  , r.mdco
  , r.mdobj
  , r.mdsct
  , r.mdtmp
  , r.mdmcu
  , r.mdcrcd
  , r.mdrea
  , r.mdcon
  , r.mdtco
  , r.mdtcn
  , r.mdcen
  , r.mdaag
  , r.llave
  , r.llave_tecnico
  , r.valor_revaluo
  , r.peso
  , case
      when r.peso is null then null
      when r.rn = 1 then r.revaluo_redondeado + (r.total_grupo - r.suma_redondeada_grupo)
      else r.revaluo_redondeado
    end as mdaag_revaluo
into #ponderado_revaluo
from repartido r;

--Eliminar
--select * from #cont_rea_consolidado
select * from #ponderado_revaluo order by llave desc
------------------------------------------------------------------------------------------
  --** Se configuran la naturaleza, cuentas y subcuentas principales y de contrapartida
  --** Se realiza la configuracion de acuerdo al valor si es negativo o positivo y la llave
------------------------------------------------------------------------------------------
if object_id ('tempdb..#dist_revaluo') is not null
  drop table #dist_revaluo;

select a.llave
  , a.mdrc
  , a.mdsul
  , a.mdsuc
  , a.mdprt
  , a.mdmod
  , a.mdss
  , a.mdpek
  , a.mdlt
  , a.mdco
  , a.mdobj as mdobj_origen
  , a.mdsct as mdsct_origen
  , a.mdtmp
  , a.mdmcu
  , a.mdcrcd
  , '' as mddl1
  , a.mdrea
  , a.mdcon
  , a.mdtco
  , a.mdtcn
  , a.mdcen
  , sum(a.mdaag_revaluo) as mdaag
  , iif(sum(a.mdaag_revaluo) < 0, 'H', 'D') as mdnat_origen
  , iif(sum(a.mdaag_revaluo) < 0, 'D', 'H') as mdnat_revaluo
  , case
      when sum(a.mdaag_revaluo) < 0 and llave in (1, 2, 5, 6) then '513535'
      when sum(a.mdaag_revaluo) < 0 and llave in (3, 4, 7) then '513590'
      when sum(a.mdaag_revaluo) < 0 and llave in (8, 9, 10, 11) then '513535'
      when sum(a.mdaag_revaluo) >= 0 and llave in (1, 2, 5, 6) then '413590'
      when sum(a.mdaag_revaluo) >= 0 and llave in (3, 4, 7) then '413535'
      when sum(a.mdaag_revaluo) >= 0 and llave in (8, 9, 10, 11) then '413590'
      else '999999'
    end as mdobj_revaluo
  , case
      when sum(a.mdaag_revaluo) < 0 and llave in (1, 2, 5, 6) then '0101'
      when sum(a.mdaag_revaluo) < 0 and llave in (3, 4, 7) then '04'
      when sum(a.mdaag_revaluo) < 0 and llave in (8, 9, 10, 11) then '0101'
      when sum(a.mdaag_revaluo) >= 0 and llave in (1, 2, 5, 6) then '04'
      when sum(a.mdaag_revaluo) >= 0 and llave in (3, 4, 7) then '0104'
      when sum(a.mdaag_revaluo) >= 0 and llave in (8, 9, 10, 11) then '04'
      else '999999'
    end as mdsct_revaluo
into #dist_revaluo
--select *
from #ponderado_revaluo a
where a.mdaag_revaluo is not null
group by a.llave
  , a.mdrc
  , a.mdsul
  , a.mdsuc
  , a.mdprt
  , a.mdmod
  , a.mdss
  , a.mdpek
  , a.mdlt
  , a.mdco
  , a.mdobj
  , a.mdsct
  , a.mdtmp
  , a.mdmcu
  , a.mdcrcd
  , a.mdrea
  , a.mdcon
  , a.mdtco
  , a.mdtcn
  , a.mdcen

select * from #dist_revaluo

------------------------------------------------------------------------------------------
  --** Se registra la información en la tabla final del proceso de revaluo reaseguros
------------------------------------------------------------------------------------------
delete from liberty.middleware.base_revaluo_reaseguros_h
where mdpek = @periodo;

insert into liberty.middleware.base_revaluo_reaseguros_h (
  mdrc
  , mdsul
  , mdsuc
  , mdprt
  , mdmod
  , mdss
  , mdpek
  , mdlt
  , mdco
  , mdobj
  , mdsct
  , mdtmp
  , mdmcu
  , mdcrcd
  , mdrea
  , mdcon
  , mdtco
  , mdtcn
  , mdcen
  , mdnat
  , mdaag
  , fuente
  , mdint
  , mdfgn
  , mdhgn
  , mdpid
  , mdusu
  , fecha_cargue
)
select b.*
  , 'IAXIS' fuente
  , '1ALYINCREA260430' mdint
  , 20260506 mdfgn
  , 121532 mdhgn
  , 'P_MW_INTERFAZ_REASEGURO' mdpid
  , 'LCOL_V' mdusu
  , getdate() as fecha_cargue
from (
select a.mdrc
  , a.mdsul
  , a.mdsuc
  , a.mdprt
  , a.mdmod
  , a.mdss
  , a.mdpek
  , a.mdlt
  , a.mdco
  , a.mdobj_origen as mdobj
  , a.mdsct_origen as mdsct
  , a.mdtmp
  , a.mdmcu
  , a.mdcrcd
  , a.mdrea
  , a.mdcon
  , a.mdtco
  , a.mdtcn
  , a.mdcen
  , a.mdnat_origen as mdnat
  , abs(a.mdaag) as mdaag
from #dist_revaluo a
union all
select a.mdrc
  , a.mdsul
  , a.mdsuc
  , a.mdprt
  , a.mdmod
  , a.mdss
  , a.mdpek
  , a.mdlt
  , a.mdco
  , a.mdobj_revaluo as mdobj
  , a.mdsct_revaluo as mdsct
  , a.mdtmp
  , a.mdmcu
  , a.mdcrcd
  , a.mdrea
  , a.mdcon
  , a.mdtco
  , a.mdtcn
  , a.mdcen
  , a.mdnat_revaluo as mdnat
  , abs(a.mdaag) as mdaag
from #dist_revaluo a
) b

/*-----------------------------------------------------------------------------------
Validaciones
-----------------------------------------------------------------------------------*/
-- 1) Grupos que NO cuadran con el total redondeado
select llave_tecnico,
       max(round(valor_revaluo, 0))          as total_esperado,
       sum(mdaag_revaluo)                    as suma_repartida,
       max(round(valor_revaluo, 0)) - sum(mdaag_revaluo) as diferencia
from #ponderado_revaluo
group by llave_tecnico
having abs(max(round(valor_revaluo, 0)) - sum(mdaag_revaluo)) > 0;

-- 2) Grupos cuyos pesos no suman 1 (posible problema de datos en el consolidado)
select llave_tecnico,
       sum(peso) as suma_pesos
from #ponderado_revaluo
group by llave_tecnico
having abs(sum(peso) - 1) > 0.0001;

-- 3) Grupos con valor a repartir pero sin ninguna fila con peso
select llave_tecnico,
       max(valor_revaluo) as valor_revaluo
from #ponderado_revaluo
group by llave_tecnico
having count(peso) = 0 and max(valor_revaluo) <> 0;

-- 4) Resumen general: total de filas y que todos los montos sean enteros
select count(*)                              as filas,
       sum(case when mdaag_revaluo is null then 1 else 0 end) as filas_nulas,
       sum(case when mdaag_revaluo <> round(mdaag_revaluo, 0) then 1 else 0 end) as no_enteros
from #ponderado_revaluo;
/*-----------------------------------------------------------------------------------
99 Fin
-----------------------------------------------------------------------------------*/
END