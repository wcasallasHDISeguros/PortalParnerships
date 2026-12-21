-- ===================================================================================
-- HDI Colombia | Proyecto Middleware - IPA 07 Reaseguros
-- Migracion SQL Server a Amazon Redshift
-- Wilson Casallas Castro | Kibernum
-- Version: 2026-12-21 | Consolidacion posterior al cargue staging y fecha_cargue
--
-- Crear este procedimiento conectado a la base de datos liberty en Redshift.
-- Prerrequisito: las dos tablas staging deben estar cargadas y validadas por SSIS:
--   stg_liberty.middleware.reaseguro_as400
--   stg_liberty.middleware.reaseguro_iaxis
-- Este SP solo consulta las tablas staging: no las vacia ni las modifica.
--
-- Cambio 2026-12-21: se incluye fecha_cargue solo en los dos INSERT de base_reaseguros_h.
-- Correccion: dwh_reaseguro_dia y dwh_reaseguro_h no tienen la columna fecha_cargue;
-- se conserva en estas tablas el INSERT original, sin modificar sus estructuras.
-- Hora local de Colombia: CONVERT_TIMEZONE('UTC', 'America/Bogota', GETDATE()).
-- La conexion SSIS/Redshift debe tener la zona horaria de sesion en UTC.
-- Los campos MDFCG, MDHCG, FECHA_CARGUE_DWH y HORA_CARGUE_DWH se conservan.
-- Alcance: secciones 1.3, 2.1 y 2.2 del SP original.
-- Se conserva la regla de negocio sin agregar parametros, filtros ni validaciones.
-- Adaptaciones tecnicas:
--   * DELETE con alias de SQL Server -> DELETE FROM en Redshift.
--   * NVARCHAR(500) -> VARCHAR(500).
--   * CONVERT(numeric, ...) -> CAST(... AS DECIMAL(18,0)).
--   * TRUNCATE de la tabla diaria -> DELETE sin WHERE para evitar COMMIT implicito.
--   * Se agregan terminadores de sentencia requeridos por PL/pgSQL.
--
-- IMPORTANTE: sustituye completamente el diario y los periodos correspondientes
-- de las tablas historicas. Verificar DDL, tipos de datos y cifras de destino.
-- Validacion de codigo estatica; ejecucion en Redshift pendiente.
-- ===================================================================================

/*-----------------------------------------------------------------------------------
2023/03/31 Liberty MAC
  AITSSD-6666 Automatización del proceso de cargue de la interfaz de reaseguros
2024/05/22 Liberty MAC
  AITSSD-13789 No traer la informacion de IR
2024/11/03 Liberty MAC
  Agregar cargue de historicos extracciones
-----------------------------------------------------------------------------------*/

CREATE OR REPLACE PROCEDURE middleware.pro_dwh_reaseguro_dia()
AS $$
BEGIN

/*-----------------------------------------------------------------------------------
1.3.Cargue historicos extracción
-----------------------------------------------------------------------------------*/
delete from middleware.base_reaseguros_h
where mdpek in (
		select distinct mdpek 
		from stg_liberty.middleware.reaseguro_as400
		union
		select distinct mdpek 
		from stg_liberty.middleware.reaseguro_iaxis
	)
;

insert into middleware.base_reaseguros_h (
	fuente
	,MDSS
	,MDINT
	,MDPEK
	,MDCNT
	,MDCO
	,MDRC
	,MDSUL
	,MDSUC
	,MDMCU
	,MDDCT
	,MDICUT
	,MDLT
	,MDOBJ
	,MDSCT
	,MDDL1
	,MDARE
	,MDCEN
	,MDREA
	,MDNAT
	,MDORR
	,MDPRT
	,MDPRR
	,MDCOR
	,MDCIR
	,MDPZA
	,MDCTD
	,MDREP
	,MDMTR
	,MDTXP
	,MDTXN
	,MDDV
	,MDTCO
	,MDACO
	,MDCON
	,MDVCT
	,MDTMP
	,MDAGL
	,MDAGC
	,MDDIV
	,MDFIE
	,MDFFE
	,MDFIC
	,MDFFC
	,MDFFS
	,MDFMV
	,MDNSN
	,MDMOD
	,MDTNV
	,MDTRS
	,MDOPG
	,MDCPG
	,MDMCT
	,MDCRCD
	,MDAAG
	,MDTCP
	,MDTCN
	,MDFUT1
	,MDFUT2
	,MDFUT3
	,MDFUT4
	,MDFGN
	,MDHGN
	,MDPID
	,MDUSU
	,MDFCG
	,MDHCG
	,fecha_cargue
)
select 'AS400' fuenrte
	,MDSS
	,MDINT
	,MDPEK
	,MDCNT
	,MDCO
	,MDRC
	,MDSUL
	,MDSUC
	,MDMCU
	,MDDCT
	,MDICUT
	,MDLT
	,MDOBJ
	,MDSCT
	,MDDL1
	,MDARE
	,MDCEN
	,MDREA
	,MDNAT
	,MDORR
	,MDPRT
	,MDPRR
	,MDCOR
	,MDCIR
	,MDPZA
	,MDCTD
	,MDREP
	,MDMTR
	,MDTXP
	,MDTXN
	,MDDV
	,MDTCO
	,MDACO
	,MDCON
	,MDVCT
	,MDTMP
	,MDAGL
	,MDAGC
	,MDDIV
	,MDFIE
	,MDFFE
	,MDFIC
	,MDFFC
	,MDFFS
	,MDFMV
	,MDNSN
	,MDMOD
	,MDTNV
	,MDTRS
	,MDOPG
	,MDCPG
	,MDMCT
	,MDCRCD
	,MDAAG
	,MDTCP
	,MDTCN
	,MDFUT1
	,MDFUT2
	,MDFUT3
	,MDFUT4
	,MDFGN
	,MDHGN
	,MDPID
	,MDUSU
	,MDFCG
	,MDHCG
	,CONVERT_TIMEZONE('UTC', 'America/Bogota', GETDATE()) AS fecha_cargue
from stg_liberty.middleware.reaseguro_as400;

insert into middleware.base_reaseguros_h (
	fuente
	,MDSS
	,MDINT
	,MDPEK
	,MDCNT
	,MDCO
	,MDRC
	,MDSUL
	,MDSUC
	,MDMCU
	,MDDCT
	,MDICUT
	,MDLT
	,MDOBJ
	,MDSCT
	,MDDL1
	,MDARE
	,MDCEN
	,MDREA
	,MDNAT
	,MDORR
	,MDPRT
	,MDPRR
	,MDCOR
	,MDCIR
	,MDPZA
	,MDCTD
	,MDREP
	,MDMTR
	,MDTXP
	,MDTXN
	,MDDV
	,MDTCO
	,MDACO
	,MDCON
	,MDVCT
	,MDTMP
	,MDAGL
	,MDAGC
	,MDDIV
	,MDFIE
	,MDFFE
	,MDFIC
	,MDFFC
	,MDFFS
	,MDFMV
	,MDNSN
	,MDMOD
	,MDTNV
	,MDTRS
	,MDOPG
	,MDCPG
	,MDMCT
	,MDCRCD
	,MDAAG
	,MDTCP
	,MDTCN
	,MDFUT1
	,MDFUT2
	,MDFUT3
	,MDFUT4
	,MDFGN
	,MDHGN
	,MDPID
	,MDUSU
	,MDFCG
	,MDHCG
	,fecha_cargue
)
select 'IAXIS' fuente
	,MDSS
	,MDINT
	,MDPEK
	,MDCNT
	,MDCO
	,MDRC
	,MDSUL
	,MDSUC
	,MDMCU
	,MDDCT
	,MDICUT
	,MDLT
	,MDOBJ
	,MDSCT
	,MDDL1
	,MDARE
	,MDCEN
	,MDREA
	,MDNAT
	,MDORR
	,MDPRT
	,MDPRR
	,MDCOR
	,MDCIR
	,MDPZA
	,MDCTD
	,MDREP
	,MDMTR
	,MDTXP
	,MDTXN
	,MDDV
	,MDTCO
	,MDACO
	,MDCON
	,MDVCT
	,MDTMP
	,MDAGL
	,MDAGC
	,MDDIV
	,MDFIE
	,MDFFE
	,MDFIC
	,MDFFC
	,MDFFS
	,MDFMV
	,MDNSN
	,MDMOD
	,MDTNV
	,MDTRS
	,MDOPG
	,MDCPG
	,MDMCT
	,MDCRCD
	,MDAAG
	,MDTCP
	,MDTCN
	,MDFUT1
	,MDFUT2
	,MDFUT3
	,MDFUT4
	,MDFGN
	,MDHGN
	,MDPID
	,MDUSU
	,MDFCG
	,MDHCG
	,CONVERT_TIMEZONE('UTC', 'America/Bogota', GETDATE()) AS fecha_cargue
from stg_liberty.middleware.reaseguro_iaxis;

/*-----------------------------------------------------------------------------------
2.1.Cargue datos del mes
-----------------------------------------------------------------------------------*/
delete from middleware.dwh_reaseguro_dia
;

insert into middleware.dwh_reaseguro_dia (
	SISTEMA
	,INTERFACE
	,PERIODO
	,FECHA
	,COMPANIA
	,RAMO_CONTABLE
	,SUCURSAL_PROD
	,SUCURSAL_CONTABLE
	,UNIDAD_NEGOCIOS
	,TIPO_DOC_CONTABLE
	,TIPO_BATCH_CONT
	,LIBRO
	,CUENTA_LOCAL
	,SUBCUENTA_LOCAL
	,DESCRIPCION_CUENTA_SUB
	,AFILIADO_REASEGUROS
	,CODIGO_ENTIDAD
	,CODIGO_REASEGURADOR
	,NATURALEZA_CONTABLE
	,ORIGEN_REASEGUROS
	,CODIGO_RAMO_PRODUCTO
	,RAMO_PRODUCTO_REASEGUROS
	,CONCEPTO_RECAUDO
	,CIA_REASEGUROS
	,MDPZA
	,MDCTD
	,MDREP
	,TERCERO_REQUERIDO_SAP
	,TIPO_ID_TERCERO
	,NUM_ID_TERCERO
	,DIGITO_VERIFICACION
	,TIPO_CONTRATO
	,ANO_CONTRATO
	,NUMERO_CONTRATO
	,VERSION_CONTRATO
	,TIPO_MOV_POLIZA
	,AGENTE_LIDER
	,AGENTE_COCORRETAJE
	,MDDIV
	,MDFIE
	,MDFFE
	,MDFIC
	,MDFFC
	,MDFFS
	,MDFMV
	,NUMERO_SINIESTRO
	,MODALIDAD
	,TIPO_NOV_SINIESTRO
	,TIPO_RESERVA_SINIES
	,ORDEN_PAGO_SINIEST
	,CONCEPTO_PAGO_SINIEST
	,MARCA_CATAST_SINIEST
	,MONEDA
	,VALOR_RUBRO
	,TIPO_ID
	,NUMERO_ID
	,FUTURO_1
	,FUTURO_2
	,FUTURO_3
	,FUTURO_4
	,FECHA_GENERA_INTERFACE
	,HORA_GENERA_INTERFACE
	,PROGRAMA_INTERFACE
	,USUARIO_INTERFACE
	,FECHA_CARGUE_DWH
	,HORA_CARGUE_DWH
)
select b.SISTEMA --MDSS
	,b.INTERFACE --MDINT
	,b.PERIODO --MDPEK
	,b.FECHA --MDCNT
	,b.COMPANIA --MDCO
	,b.RAMO_CONTABLE --MDRC
	,b.SUCURSAL_PROD --MDSUL
	,b.SUCURSAL_CONTABLE --MDSUC
	,b.UNIDAD_NEGOCIOS --MDMCU
	,b.TIPO_DOC_CONTABLE --MDDCT
	,b.TIPO_BATCH_CONT --MDICUT
	,b.LIBRO --MDLT
	,b.CUENTA_LOCAL --MDOBJ
	,b.SUBCUENTA_LOCAL --MDSCT
	,b.DESCRIPCION_CUENTA_SUB --MDDL1
	,b.AFILIADO_REASEGUROS --MDARE
	,b.CODIGO_ENTIDAD --MDCEN
	,b.CODIGO_REASEGURADOR --MDREA
	,b.NATURALEZA_CONTABLE --MDNAT
	,b.ORIGEN_REASEGUROS --MDORR
	,b.CODIGO_RAMO_PRODUCTO --MDPRT
	,b.RAMO_PRODUCTO_REASEGUROS --MDPRR
	,b.CONCEPTO_RECAUDO --MDCOR
	,b.CIA_REASEGUROS --MDCIR
	,'' MDPZA --,b.NUMERO_POLIZA --MDPZA      --se eliminarian
	,'' MDCTD --,b.CERTIFICADO_POLIZA --MDCTD --se eliminarian
	,'' MDREP --,b.DOC_RECIBO_POLIZA --MDREP	 --se eliminarian
	,b.TERCERO_REQUERIDO_SAP --MDMTR
	,b.TIPO_ID_TERCERO --MDTXP
	,b.NUM_ID_TERCERO --MDTXN
	,b.DIGITO_VERIFICACION --MDDV
	,b.TIPO_CONTRATO --MDTCO
	,b.ANO_CONTRATO --MDACO
	,b.NUMERO_CONTRATO --MDCON
	,b.VERSION_CONTRATO --MDVCT
	,b.TIPO_MOV_POLIZA --MDTMP
	,b.AGENTE_LIDER --MDAGL
	,b.AGENTE_COCORRETAJE --MDAGC
	,'' MDDIV --,b.FECHA_EXPEDICION --MDDIV  
	,'' MDFIE --,b.FECHA_VIGENCIA --MDFIE
	,'' MDFFE --,b.FECHA_FIN_VIG --MDFFE
	,'' MDFIC --,b.FECHA_INICIO_DOC --MDFIC
	,'' MDFFC --,b.FECHA_FIN_DOC --MDFFC
	,'' MDFFS --,b.FECHA_SINIESTRO --MDFFS
	,'' MDFMV --,b.FECHA_MOVIMIENTO --MDFMV
	,b.NUMERO_SINIESTRO --MDNSN
	,b.MODALIDAD --MDMOD
	,b.TIPO_NOV_SINIESTRO --MDTNV
	,b.TIPO_RESERVA_SINIES --MDTRS
	,b.ORDEN_PAGO_SINIEST --MDOPG
	,b.CONCEPTO_PAGO_SINIEST --MDCPG
	,b.MARCA_CATAST_SINIEST --MDMCT
	,b.MONEDA --MDCRCD
	,sum(cast(b.VALOR_RUBRO AS decimal(18,0))) VALOR_RUBRO --MDAAG
	,b.TIPO_ID --MDTCP
	,b.NUMERO_ID --MDTCN
	,b.FUTURO_1 --MDFUT1
	,b.FUTURO_2 --MDFUT2
	,b.FUTURO_3 --MDFUT3
	,b.FUTURO_4 --MDFUT4
	,b.FECHA_GENERA_INTERFACE --MDFGN
	,b.HORA_GENERA_INTERFACE --MDHGN
	,b.PROGRAMA_INTERFACE --MDPID
	,b.USUARIO_INTERFACE --MDUSU
	,b.FECHA_CARGUE_DWH --MDFCG
	,b.HORA_CARGUE_DWH --MDHCG
from (
		select rtrim(ltrim(cast(a.MDSS   as varchar(500)))) as SISTEMA --MDSS
			,rtrim(ltrim(cast(a.MDINT  as varchar(500)))) as INTERFACE --MDINT
			,rtrim(ltrim(cast(a.MDPEK  as varchar(500)))) as PERIODO --MDPEK
			,rtrim(ltrim(cast(a.MDCNT  as varchar(500)))) as FECHA --MDCNT
			,rtrim(ltrim(cast(a.MDCO   as varchar(500)))) as COMPANIA --MDCO
			,rtrim(ltrim(cast(a.MDRC   as varchar(500)))) as RAMO_CONTABLE --MDRC
			,rtrim(ltrim(cast(a.MDSUL  as varchar(500)))) as SUCURSAL_PROD --MDSUL
			,rtrim(ltrim(cast(a.MDSUC  as varchar(500)))) as SUCURSAL_CONTABLE --MDSUC
			,rtrim(ltrim(cast(a.MDMCU  as varchar(500)))) as UNIDAD_NEGOCIOS --MDMCU
			,rtrim(ltrim(cast(a.MDDCT  as varchar(500)))) as TIPO_DOC_CONTABLE --MDDCT
			,rtrim(ltrim(cast(a.MDICUT as varchar(500)))) as TIPO_BATCH_CONT --MDICUT
			,rtrim(ltrim(cast(a.MDLT   as varchar(500)))) as LIBRO --MDLT
			,rtrim(ltrim(cast(a.MDOBJ  as varchar(500)))) as CUENTA_LOCAL --MDOBJ
			,rtrim(ltrim(cast(a.MDSCT  as varchar(500)))) as SUBCUENTA_LOCAL --MDSCT
			,rtrim(ltrim(cast(a.MDDL1  as varchar(500)))) as DESCRIPCION_CUENTA_SUB --MDDL1
			,rtrim(ltrim(cast(a.MDARE  as varchar(500)))) as AFILIADO_REASEGUROS --MDARE
			,rtrim(ltrim(cast(a.MDCEN  as varchar(500)))) as CODIGO_ENTIDAD --MDCEN
			,rtrim(ltrim(cast(a.MDREA  as varchar(500)))) as CODIGO_REASEGURADOR --MDREA
			,rtrim(ltrim(cast(a.MDNAT  as varchar(500)))) as NATURALEZA_CONTABLE --MDNAT
			,rtrim(ltrim(cast(a.MDORR  as varchar(500)))) as ORIGEN_REASEGUROS --MDORR
			,rtrim(ltrim(cast(a.MDPRT  as varchar(500)))) as CODIGO_RAMO_PRODUCTO --MDPRT
			,rtrim(ltrim(cast(a.MDPRR  as varchar(500)))) as RAMO_PRODUCTO_REASEGUROS --MDPRR
			,rtrim(ltrim(cast(a.MDCOR  as varchar(500)))) as CONCEPTO_RECAUDO --MDCOR
			,rtrim(ltrim(cast(a.MDCIR  as varchar(500)))) as CIA_REASEGUROS --MDCIR
			,rtrim(ltrim(cast(a.MDPZA  as varchar(500)))) as NUMERO_POLIZA --MDPZA      --se eliminarian
			,rtrim(ltrim(cast(a.MDCTD  as varchar(500)))) as CERTIFICADO_POLIZA --MDCTD --se eliminarian
			,rtrim(ltrim(cast(a.MDREP  as varchar(500)))) as DOC_RECIBO_POLIZA --MDREP	 --se eliminarian
			,rtrim(ltrim(cast(a.MDMTR  as varchar(500)))) as TERCERO_REQUERIDO_SAP --MDMTR
			,rtrim(ltrim(cast(a.MDTXP  as varchar(500)))) as TIPO_ID_TERCERO --MDTXP
			,rtrim(ltrim(cast(a.MDTXN  as varchar(500)))) as NUM_ID_TERCERO --MDTXN
			,rtrim(ltrim(cast(a.MDDV   as varchar(500)))) as DIGITO_VERIFICACION --MDDV
			,rtrim(ltrim(cast(a.MDTCO  as varchar(500)))) as TIPO_CONTRATO --MDTCO
			,rtrim(ltrim(cast(a.MDACO  as varchar(500)))) as ANO_CONTRATO --MDACO
			,rtrim(ltrim(cast(a.MDCON  as varchar(500)))) as NUMERO_CONTRATO --MDCON
			,rtrim(ltrim(cast(a.MDVCT  as varchar(500)))) as VERSION_CONTRATO --MDVCT
			,rtrim(ltrim(cast(a.MDTMP  as varchar(500)))) as TIPO_MOV_POLIZA --MDTMP
			,rtrim(ltrim(cast(a.MDAGL  as varchar(500)))) as AGENTE_LIDER --MDAGL
			,rtrim(ltrim(cast(a.MDAGC  as varchar(500)))) as AGENTE_COCORRETAJE --MDAGC
			,rtrim(ltrim(cast(a.MDDIV  as varchar(500)))) as FECHA_EXPEDICION --MDDIV  
			,rtrim(ltrim(cast(a.MDFIE  as varchar(500)))) as FECHA_VIGENCIA --MDFIE
			,rtrim(ltrim(cast(a.MDFFE  as varchar(500)))) as FECHA_FIN_VIG --MDFFE
			,rtrim(ltrim(cast(a.MDFIC  as varchar(500)))) as FECHA_INICIO_DOC --MDFIC
			,rtrim(ltrim(cast(a.MDFFC  as varchar(500)))) as FECHA_FIN_DOC --MDFFC
			,rtrim(ltrim(cast(a.MDFFS  as varchar(500)))) as FECHA_SINIESTRO --MDFFS
			,rtrim(ltrim(cast(a.MDFMV  as varchar(500)))) as FECHA_MOVIMIENTO --MDFMV
			,rtrim(ltrim(cast(a.MDNSN  as varchar(500)))) as NUMERO_SINIESTRO --MDNSN
			,rtrim(ltrim(cast(a.MDMOD  as varchar(500)))) as MODALIDAD --MDMOD
			,rtrim(ltrim(cast(a.MDTNV  as varchar(500)))) as TIPO_NOV_SINIESTRO --MDTNV
			,rtrim(ltrim(cast(a.MDTRS  as varchar(500)))) as TIPO_RESERVA_SINIES --MDTRS
			,rtrim(ltrim(cast(a.MDOPG  as varchar(500)))) as ORDEN_PAGO_SINIEST --MDOPG
			,rtrim(ltrim(cast(a.MDCPG  as varchar(500)))) as CONCEPTO_PAGO_SINIEST --MDCPG
			,rtrim(ltrim(cast(a.MDMCT  as varchar(500)))) as MARCA_CATAST_SINIEST --MDMCT
			,rtrim(ltrim(cast(a.MDCRCD as varchar(500)))) as MONEDA --MDCRCD
			,rtrim(ltrim(cast(a.MDAAG  as varchar(500)))) as VALOR_RUBRO --MDAAG
			,rtrim(ltrim(cast(a.MDTCP  as varchar(500)))) as TIPO_ID --MDTCP
			,rtrim(ltrim(cast(a.MDTCN  as varchar(500)))) as NUMERO_ID --MDTCN
			,rtrim(ltrim(cast(a.MDFUT1 as varchar(500)))) as FUTURO_1 --MDFUT1
			,rtrim(ltrim(cast(a.MDFUT2 as varchar(500)))) as FUTURO_2 --MDFUT2
			,rtrim(ltrim(cast(a.MDFUT3 as varchar(500)))) as FUTURO_3 --MDFUT3
			,rtrim(ltrim(cast(a.MDFUT4 as varchar(500)))) as FUTURO_4 --MDFUT4
			,rtrim(ltrim(cast(a.MDFGN  as varchar(500)))) as FECHA_GENERA_INTERFACE --MDFGN
			,rtrim(ltrim(cast(a.MDHGN  as varchar(500)))) as HORA_GENERA_INTERFACE --MDHGN
			,rtrim(ltrim(cast(a.MDPID  as varchar(500)))) as PROGRAMA_INTERFACE --MDPID
			,rtrim(ltrim(cast(a.MDUSU  as varchar(500)))) as USUARIO_INTERFACE --MDUSU
			,rtrim(ltrim(cast(a.MDFCG  as varchar(500)))) as FECHA_CARGUE_DWH --MDFCG
			,rtrim(ltrim(cast(a.MDHCG  as varchar(500)))) as HORA_CARGUE_DWH --MDHCG
		from stg_liberty.middleware.reaseguro_as400 a
		union all
		select rtrim(ltrim(cast(a.MDSS   as varchar(500)))) as SISTEMA --MDSS
			,rtrim(ltrim(cast(a.MDINT  as varchar(500)))) as INTERFACE --MDINT
			,rtrim(ltrim(cast(a.MDPEK  as varchar(500)))) as PERIODO --MDPEK
			,rtrim(ltrim(cast(a.MDCNT  as varchar(500)))) as FECHA --MDCNT
			,rtrim(ltrim(cast(a.MDCO   as varchar(500)))) as COMPANIA --MDCO
			,rtrim(ltrim(cast(a.MDRC   as varchar(500)))) as RAMO_CONTABLE --MDRC
			,rtrim(ltrim(cast(a.MDSUL  as varchar(500)))) as SUCURSAL_PROD --MDSUL
			,rtrim(ltrim(cast(a.MDSUC  as varchar(500)))) as SUCURSAL_CONTABLE --MDSUC
			,rtrim(ltrim(cast(a.MDMCU  as varchar(500)))) as UNIDAD_NEGOCIOS --MDMCU
			,rtrim(ltrim(cast(a.MDDCT  as varchar(500)))) as TIPO_DOC_CONTABLE --MDDCT
			,rtrim(ltrim(cast(a.MDICUT as varchar(500)))) as TIPO_BATCH_CONT --MDICUT
			,rtrim(ltrim(cast(a.MDLT   as varchar(500)))) as LIBRO --MDLT
			,rtrim(ltrim(cast(a.MDOBJ  as varchar(500)))) as CUENTA_LOCAL --MDOBJ
			,rtrim(ltrim(cast(a.MDSCT  as varchar(500)))) as SUBCUENTA_LOCAL --MDSCT
			,rtrim(ltrim(cast(a.MDDL1  as varchar(500)))) as DESCRIPCION_CUENTA_SUB --MDDL1
			,rtrim(ltrim(cast(a.MDARE  as varchar(500)))) as AFILIADO_REASEGUROS --MDARE
			,rtrim(ltrim(cast(a.MDCEN  as varchar(500)))) as CODIGO_ENTIDAD --MDCEN
			,rtrim(ltrim(cast(a.MDREA  as varchar(500)))) as CODIGO_REASEGURADOR --MDREA
			,rtrim(ltrim(cast(a.MDNAT  as varchar(500)))) as NATURALEZA_CONTABLE --MDNAT
			,rtrim(ltrim(cast(a.MDORR  as varchar(500)))) as ORIGEN_REASEGUROS --MDORR
			,rtrim(ltrim(cast(a.MDPRT  as varchar(500)))) as CODIGO_RAMO_PRODUCTO --MDPRT
			,rtrim(ltrim(cast(a.MDPRR  as varchar(500)))) as RAMO_PRODUCTO_REASEGUROS --MDPRR
			,rtrim(ltrim(cast(a.MDCOR  as varchar(500)))) as CONCEPTO_RECAUDO --MDCOR
			,rtrim(ltrim(cast(a.MDCIR  as varchar(500)))) as CIA_REASEGUROS --MDCIR
			,rtrim(ltrim(cast(a.MDPZA  as varchar(500)))) as NUMERO_POLIZA --MDPZA
			,rtrim(ltrim(cast(a.MDCTD  as varchar(500)))) as CERTIFICADO_POLIZA --MDCTD
			,rtrim(ltrim(cast(a.MDREP  as varchar(500)))) as DOC_RECIBO_POLIZA --MDREP
			,rtrim(ltrim(cast(a.MDMTR  as varchar(500)))) as TERCERO_REQUERIDO_SAP --MDMTR
			,rtrim(ltrim(cast(a.MDTXP  as varchar(500)))) as TIPO_ID_TERCERO --MDTXP
			,rtrim(ltrim(cast(a.MDTXN  as varchar(500)))) as NUM_ID_TERCERO --MDTXN
			,rtrim(ltrim(cast(a.MDDV   as varchar(500)))) as DIGITO_VERIFICACION --MDDV
			,rtrim(ltrim(cast(a.MDTCO  as varchar(500)))) as TIPO_CONTRATO --MDTCO
			,rtrim(ltrim(cast(a.MDACO  as varchar(500)))) as ANO_CONTRATO --MDACO
			,rtrim(ltrim(cast(a.MDCON  as varchar(500)))) as NUMERO_CONTRATO --MDCON
			,rtrim(ltrim(cast(a.MDVCT  as varchar(500)))) as VERSION_CONTRATO --MDVCT
			,rtrim(ltrim(cast(a.MDTMP  as varchar(500)))) as TIPO_MOV_POLIZA --MDTMP
			,rtrim(ltrim(cast(a.MDAGL  as varchar(500)))) as AGENTE_LIDER --MDAGL
			,rtrim(ltrim(cast(a.MDAGC  as varchar(500)))) as AGENTE_COCORRETAJE --MDAGC
			,rtrim(ltrim(cast(a.MDDIV  as varchar(500)))) as FECHA_EXPEDICION --MDDIV
			,rtrim(ltrim(cast(a.MDFIE  as varchar(500)))) as FECHA_VIGENCIA --MDFIE
			,rtrim(ltrim(cast(a.MDFFE  as varchar(500)))) as FECHA_FIN_VIG --MDFFE
			,rtrim(ltrim(cast(a.MDFIC  as varchar(500)))) as FECHA_INICIO_DOC --MDFIC
			,rtrim(ltrim(cast(a.MDFFC  as varchar(500)))) as FECHA_FIN_DOC --MDFFC
			,rtrim(ltrim(cast(a.MDFFS  as varchar(500)))) as FECHA_SINIESTRO --MDFFS
			,rtrim(ltrim(cast(a.MDFMV  as varchar(500)))) as FECHA_MOVIMIENTO --MDFMV
			,rtrim(ltrim(cast(a.MDNSN  as varchar(500)))) as NUMERO_SINIESTRO --MDNSN
			,rtrim(ltrim(cast(a.MDMOD  as varchar(500)))) as MODALIDAD --MDMOD
			,rtrim(ltrim(cast(a.MDTNV  as varchar(500)))) as TIPO_NOV_SINIESTRO --MDTNV
			,rtrim(ltrim(cast(a.MDTRS  as varchar(500)))) as TIPO_RESERVA_SINIES --MDTRS
			,rtrim(ltrim(cast(a.MDOPG  as varchar(500)))) as ORDEN_PAGO_SINIEST --MDOPG
			,rtrim(ltrim(cast(a.MDCPG  as varchar(500)))) as CONCEPTO_PAGO_SINIEST --MDCPG
			,rtrim(ltrim(cast(a.MDMCT  as varchar(500)))) as MARCA_CATAST_SINIEST --MDMCT
			,rtrim(ltrim(cast(a.MDCRCD as varchar(500)))) as MONEDA --MDCRCD
			,rtrim(ltrim(cast(a.MDAAG  as varchar(500)))) as VALOR_RUBRO --MDAAG
			,rtrim(ltrim(cast(a.MDTCP  as varchar(500)))) as TIPO_ID --MDTCP
			,rtrim(ltrim(cast(a.MDTCN  as varchar(500)))) as NUMERO_ID --MDTCN
			,rtrim(ltrim(cast(a.MDFUT1 as varchar(500)))) as FUTURO_1 --MDFUT1
			,rtrim(ltrim(cast(a.MDFUT2 as varchar(500)))) as FUTURO_2 --MDFUT2
			,rtrim(ltrim(cast(a.MDFUT3 as varchar(500)))) as FUTURO_3 --MDFUT3
			,rtrim(ltrim(cast(a.MDFUT4 as varchar(500)))) as FUTURO_4 --MDFUT4
			,rtrim(ltrim(cast(a.MDFGN  as varchar(500)))) as FECHA_GENERA_INTERFACE --MDFGN
			,rtrim(ltrim(cast(a.MDHGN  as varchar(500)))) as HORA_GENERA_INTERFACE --MDHGN
			,rtrim(ltrim(cast(a.MDPID  as varchar(500)))) as PROGRAMA_INTERFACE --MDPID
			,rtrim(ltrim(cast(a.MDUSU  as varchar(500)))) as USUARIO_INTERFACE --MDUSU
			,rtrim(ltrim(cast(a.MDFCG  as varchar(500)))) as FECHA_CARGUE_DWH --MDFCG
			,rtrim(ltrim(cast(a.MDHCG  as varchar(500)))) as HORA_CARGUE_DWH --MDHCG
		from stg_liberty.middleware.reaseguro_iaxis a
	) b
group by b.SISTEMA --MDSS
	,b.INTERFACE --MDINT
	,b.PERIODO --MDPEK
	,b.FECHA --MDCNT
	,b.COMPANIA --MDCO
	,b.RAMO_CONTABLE --MDRC
	,b.SUCURSAL_PROD --MDSUL
	,b.SUCURSAL_CONTABLE --MDSUC
	,b.UNIDAD_NEGOCIOS --MDMCU
	,b.TIPO_DOC_CONTABLE --MDDCT
	,b.TIPO_BATCH_CONT --MDICUT
	,b.LIBRO --MDLT
	,b.CUENTA_LOCAL --MDOBJ
	,b.SUBCUENTA_LOCAL --MDSCT
	,b.DESCRIPCION_CUENTA_SUB --MDDL1
	,b.AFILIADO_REASEGUROS --MDARE
	,b.CODIGO_ENTIDAD --MDCEN
	,b.CODIGO_REASEGURADOR --MDREA
	,b.NATURALEZA_CONTABLE --MDNAT
	,b.ORIGEN_REASEGUROS --MDORR
	,b.CODIGO_RAMO_PRODUCTO --MDPRT
	,b.RAMO_PRODUCTO_REASEGUROS --MDPRR
	,b.CONCEPTO_RECAUDO --MDCOR
	,b.CIA_REASEGUROS --MDCIR
	--,b.NUMERO_POLIZA --MDPZA      --se eliminarian
	--,b.CERTIFICADO_POLIZA --MDCTD --se eliminarian
	--,b.DOC_RECIBO_POLIZA --MDREP	 --se eliminarian
	,b.TERCERO_REQUERIDO_SAP --MDMTR
	,b.TIPO_ID_TERCERO --MDTXP
	,b.NUM_ID_TERCERO --MDTXN
	,b.DIGITO_VERIFICACION --MDDV
	,b.TIPO_CONTRATO --MDTCO
	,b.ANO_CONTRATO --MDACO
	,b.NUMERO_CONTRATO --MDCON
	,b.VERSION_CONTRATO --MDVCT
	,b.TIPO_MOV_POLIZA --MDTMP
	,b.AGENTE_LIDER --MDAGL
	,b.AGENTE_COCORRETAJE --MDAGC
	--,b.FECHA_EXPEDICION --MDDIV  
	--,b.FECHA_VIGENCIA --MDFIE
	--,b.FECHA_FIN_VIG --MDFFE
	--,b.FECHA_INICIO_DOC --MDFIC
	--,b.FECHA_FIN_DOC --MDFFC
	--,b.FECHA_SINIESTRO --MDFFS
	--,b.FECHA_MOVIMIENTO --MDFMV
	,b.NUMERO_SINIESTRO --MDNSN
	,b.MODALIDAD --MDMOD
	,b.TIPO_NOV_SINIESTRO --MDTNV
	,b.TIPO_RESERVA_SINIES --MDTRS
	,b.ORDEN_PAGO_SINIEST --MDOPG
	,b.CONCEPTO_PAGO_SINIEST --MDCPG
	,b.MARCA_CATAST_SINIEST --MDMCT
	,b.MONEDA --MDCRCD
	--,b.VALOR_RUBRO --MDAAG
	,b.TIPO_ID --MDTCP
	,b.NUMERO_ID --MDTCN
	,b.FUTURO_1 --MDFUT1
	,b.FUTURO_2 --MDFUT2
	,b.FUTURO_3 --MDFUT3
	,b.FUTURO_4 --MDFUT4
	,b.FECHA_GENERA_INTERFACE --MDFGN
	,b.HORA_GENERA_INTERFACE --MDHGN
	,b.PROGRAMA_INTERFACE --MDPID
	,b.USUARIO_INTERFACE --MDUSU
	,b.FECHA_CARGUE_DWH --MDFCG
	,b.HORA_CARGUE_DWH --MDHCG
;

/*-----------------------------------------------------------------------------------
2.2.Cargue datos historicos
-----------------------------------------------------------------------------------*/
delete from middleware.dwh_reaseguro_h
where periodo in (select distinct periodo from middleware.dwh_reaseguro_dia)
;

insert into middleware.dwh_reaseguro_h (
	SISTEMA
	,INTERFACE
	,PERIODO
	,FECHA
	,COMPANIA
	,RAMO_CONTABLE
	,SUCURSAL_PROD
	,SUCURSAL_CONTABLE
	,UNIDAD_NEGOCIOS
	,TIPO_DOC_CONTABLE
	,TIPO_BATCH_CONT
	,LIBRO
	,CUENTA_LOCAL
	,SUBCUENTA_LOCAL
	,DESCRIPCION_CUENTA_SUB
	,AFILIADO_REASEGUROS
	,CODIGO_ENTIDAD
	,CODIGO_REASEGURADOR
	,NATURALEZA_CONTABLE
	,ORIGEN_REASEGUROS
	,CODIGO_RAMO_PRODUCTO
	,RAMO_PRODUCTO_REASEGUROS
	,CONCEPTO_RECAUDO
	,CIA_REASEGUROS
	,MDPZA
	,MDCTD
	,MDREP
	,TERCERO_REQUERIDO_SAP
	,TIPO_ID_TERCERO
	,NUM_ID_TERCERO
	,DIGITO_VERIFICACION
	,TIPO_CONTRATO
	,ANO_CONTRATO
	,NUMERO_CONTRATO
	,VERSION_CONTRATO
	,TIPO_MOV_POLIZA
	,AGENTE_LIDER
	,AGENTE_COCORRETAJE
	,MDDIV
	,MDFIE
	,MDFFE
	,MDFIC
	,MDFFC
	,MDFFS
	,MDFMV
	,NUMERO_SINIESTRO
	,MODALIDAD
	,TIPO_NOV_SINIESTRO
	,TIPO_RESERVA_SINIES
	,ORDEN_PAGO_SINIEST
	,CONCEPTO_PAGO_SINIEST
	,MARCA_CATAST_SINIEST
	,MONEDA
	,VALOR_RUBRO
	,TIPO_ID
	,NUMERO_ID
	,FUTURO_1
	,FUTURO_2
	,FUTURO_3
	,FUTURO_4
	,FECHA_GENERA_INTERFACE
	,HORA_GENERA_INTERFACE
	,PROGRAMA_INTERFACE
	,USUARIO_INTERFACE
	,FECHA_CARGUE_DWH
	,HORA_CARGUE_DWH
)
select SISTEMA
	,INTERFACE
	,PERIODO
	,FECHA
	,COMPANIA
	,RAMO_CONTABLE
	,SUCURSAL_PROD
	,SUCURSAL_CONTABLE
	,UNIDAD_NEGOCIOS
	,TIPO_DOC_CONTABLE
	,TIPO_BATCH_CONT
	,LIBRO
	,CUENTA_LOCAL
	,SUBCUENTA_LOCAL
	,DESCRIPCION_CUENTA_SUB
	,AFILIADO_REASEGUROS
	,CODIGO_ENTIDAD
	,CODIGO_REASEGURADOR
	,NATURALEZA_CONTABLE
	,ORIGEN_REASEGUROS
	,CODIGO_RAMO_PRODUCTO
	,RAMO_PRODUCTO_REASEGUROS
	,CONCEPTO_RECAUDO
	,CIA_REASEGUROS
	,MDPZA
	,MDCTD
	,MDREP
	,TERCERO_REQUERIDO_SAP
	,TIPO_ID_TERCERO
	,NUM_ID_TERCERO
	,DIGITO_VERIFICACION
	,TIPO_CONTRATO
	,ANO_CONTRATO
	,NUMERO_CONTRATO
	,VERSION_CONTRATO
	,TIPO_MOV_POLIZA
	,AGENTE_LIDER
	,AGENTE_COCORRETAJE
	,MDDIV
	,MDFIE
	,MDFFE
	,MDFIC
	,MDFFC
	,MDFFS
	,MDFMV
	,NUMERO_SINIESTRO
	,MODALIDAD
	,TIPO_NOV_SINIESTRO
	,TIPO_RESERVA_SINIES
	,ORDEN_PAGO_SINIEST
	,CONCEPTO_PAGO_SINIEST
	,MARCA_CATAST_SINIEST
	,MONEDA
	,VALOR_RUBRO
	,TIPO_ID
	,NUMERO_ID
	,FUTURO_1
	,FUTURO_2
	,FUTURO_3
	,FUTURO_4
	,FECHA_GENERA_INTERFACE
	,HORA_GENERA_INTERFACE
	,PROGRAMA_INTERFACE
	,USUARIO_INTERFACE
	,FECHA_CARGUE_DWH
	,HORA_CARGUE_DWH
from middleware.dwh_reaseguro_dia;

/*-----------------------------------------------------------------------------------
99 Fin
-----------------------------------------------------------------------------------*/
END;
$$ LANGUAGE plpgsql;

-- Ejecutar desde SSIS despues de validar ambas tablas staging (base liberty):
-- CALL middleware.pro_dwh_reaseguro_dia();
