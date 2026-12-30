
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
--  CALL middleware.pro_dwh_revaluo_reaseguro_dia();
-- ========================================================================
-- Migracion Redshift - Wilson Casallas / Kibernum - HDI Colombia
-- 2026-12-29
-- Mantiene calculo tecnico, signos, llaves, reparto, filtros y tablas target.
-- 1. El periodo se obtiene de stg_liberty.middleware.reaseguro_iaxis.
--    Se exige un unico periodo en staging (el mismo que usa el Python).
-- 2. Los 3 OPENQUERY Oracle se trasladaron a Data Flows de SSIS.
--    Se cargan staging productivas y se registran los conteos en la tabla
--    revaluo_reaseguro_control_extraccion antes de invocar el SP.
-- 3. Tablas temporales de sesion: CTAS, sin TRUNCATE ni COMMIT interno.
-- 4. Validacion TRM: RAISE EXCEPTION, SSIS se encarga del correo de error.
-- 5. Los SELECT diagnosticos del SP original se mantienen como conteos
--    RAISE INFO (ver detalle en temporales de la misma sesion DBeaver).
-- 6. fecha_insercion y fecha_cargue se registran en America/Bogota.
-- 7. Adaptacion numerica: cociente a 6 decimales y LOWER(concepto) para
--    conservar agrupacion de Cuenta corriente / Cuenta Corriente de SQL Server.
--    Validar cifras y tipos de las tablas existentes en ambiente antes de liberar.
-- 8. Se mantiene codigo mdint/mdfgn/mdhgn fijo del original; no se cambia
--    esa regla sin aprobacion. Periodos acumulados <= periodo y desde 202603.
--    Revisar disponibilidad historica de las 3 tablas del tecnico antes de CALL.
-- 2026-12-30: Integracion con el flujo SSIS Validacion_Carga_STG_Control.
--    Se corrige el comentario de la seccion 1.1. No se cambia la logica de calculo.
-- ========================================================================
CREATE OR REPLACE PROCEDURE middleware.pro_dwh_revaluo_reaseguro_dia()
AS $$
DECLARE
    v_periodo INTEGER;
    v_periodos BIGINT;
    v_fecha_proceso DATE;
    v_trm BIGINT;
    v_control BIGINT;
    v_xl BIGINT;
    v_tecnico BIGINT;
    v_contable BIGINT;
    v_exp_xl BIGINT;
    v_exp_tecnico BIGINT;
    v_exp_contable BIGINT;
    v_grupos_diferencia BIGINT;
    v_grupos_peso BIGINT;
    v_grupos_sin_peso BIGINT;
    v_filas BIGINT;
    v_nulas BIGINT;
    v_no_enteros BIGINT;
BEGIN
    /* 0. Definir periodo y validar la fuente del IPA-07. */
    SELECT COUNT(DISTINCT CAST(mdpek AS INTEGER)), MIN(CAST(mdpek AS INTEGER))
    INTO v_periodos, v_periodo
    FROM stg_liberty.middleware.reaseguro_iaxis
    WHERE mdpek IS NOT NULL;

    IF v_periodos <> 1 OR v_periodo IS NULL THEN
        RAISE EXCEPTION 'IPA-15: se requiere un unico periodo contable del IPA-07. Encontrados: %', v_periodos;
    END IF;
    IF v_periodo < 100001 OR v_periodo > 999912 OR MOD(v_periodo, 100) NOT BETWEEN 1 AND 12 THEN
        RAISE EXCEPTION 'IPA-15: periodo invalido %', v_periodo;
    END IF;

    v_fecha_proceso := LAST_DAY(TO_DATE(CAST(v_periodo AS VARCHAR(6)) || '01', 'YYYYMMDD'));
    RAISE INFO 'IPA-15: periodo %, fecha revaluo %', v_periodo, v_fecha_proceso;

    /* 0.2. Abortar si falta la TRM de fin de mes. */
    SELECT COUNT(*) INTO v_trm
    FROM liberty.as400.eco_tipocambio
    WHERE CAST(fcambio AS DATE) = v_fecha_proceso;

    IF v_trm = 0 THEN
        RAISE EXCEPTION 'ERROR IPA REVALUO REASEGUROS - No hay TRM de fin de mes. Periodo %, fecha %', v_periodo, v_fecha_proceso;
    END IF;

    /* Control de las 3 extracciones que reemplazan OPENQUERY.
       Una extraccion puede devolver cero filas; el control distingue
       ese caso de una carga nunca ejecutada. Completar las tres cargas y registrar
       el control en SSIS antes del CALL. */
    SELECT COUNT(*), MAX(filas_xl), MAX(filas_np_pg_tecnico), MAX(filas_np_pg_contable)
      INTO v_control, v_exp_xl, v_exp_tecnico, v_exp_contable
    FROM stg_liberty.middleware.revaluo_reaseguro_control_extraccion
    WHERE periodo_carga = v_periodo;

    IF v_control <> 1 THEN
        RAISE EXCEPTION 'IPA-15: ejecutar extraccion OPENQUERY del periodo % antes del SP; control encontrado: %', v_periodo, v_control;
    END IF;
    SELECT COUNT(*) INTO v_xl FROM stg_liberty.middleware.revaluo_reaseguro_xl
        WHERE periodo_carga = v_periodo AND periodo_contable_analisis = v_periodo;
    SELECT COUNT(*) INTO v_tecnico FROM stg_liberty.middleware.revaluo_reaseguro_np_pg_tecnico
        WHERE periodo_carga = v_periodo AND periodo_contable_analisis = v_periodo;
    SELECT COUNT(*) INTO v_contable FROM stg_liberty.middleware.revaluo_reaseguro_np_pg_contable
        WHERE periodo_carga = v_periodo AND mdpek = v_periodo;
    IF v_xl <> v_exp_xl OR v_tecnico <> v_exp_tecnico OR v_contable <> v_exp_contable THEN
        RAISE EXCEPTION 'IPA-15: conteos de staging OPENQUERY no coinciden con control. Periodo %', v_periodo;
    END IF;

/* 1.1. El Python Revaluo_Reaseguros_Extrae_Tecnico.py se ejecuta
   en SSIS antes de este procedimiento. */

/*-----------------------------------------------------------------------------------
1.2.Traer data de contrato proporcional y facultativo
-----------------------------------------------------------------------------------*/
drop table if exists tmp_ipa15_data
;
CREATE TEMP TABLE tmp_ipa15_data (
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
);
insert into tmp_ipa15_data (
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
	,v_periodo periodo_contable_analisis
	,CAST(t.periodo_contable AS INTEGER)
	,CAST(t.compania AS VARCHAR(5))
	,CAST(t.ramo_contable AS INTEGER)
	,CAST(t.ramo_prod AS VARCHAR(10))
	,CAST(t.sucursal AS INTEGER)
	,RIGHT('0' || CAST(t.compania AS VARCHAR(32)), 2)
    || RIGHT('00' || CAST(t.ramo_contable as varchar(3)), 3) 
    || RIGHT('00' || CAST(t.sucursal as varchar(3)), 3) as unidad_negocios
	,CAST(t.tipo_contrato AS VARCHAR(2))
	,CAST(t.cod_reasegurador AS INTEGER)
	,CAST(t.reasegurador AS VARCHAR(100))
	,CAST(t.corredor AS INTEGER)
	,CAST(t.contrato AS VARCHAR(20))
	,CAST(t.poliza AS INTEGER)
	,CAST(t.icomisi AS NUMERIC(34,6)) valor
	,CAST(t.icomisi_moncon AS NUMERIC(34,2)) valor_pesos
	,(CASE WHEN t.icomisi <> 0 THEN t.icomisi_moncon / t.icomisi ELSE 0 END) trm_emision
--select *
from liberty.financiero.revaluo_reaseguro_1_proporcional_facultativo t
where CAST(t.periodo_contable AS INTEGER) <= v_periodo

union all

select '6.Reembolso reservas' fuente
	,'Depositos' concepto
	,v_periodo periodo_contable_analisis
	,CAST(t.periodo_contable AS INTEGER)
	,CAST(t.compania AS VARCHAR(5))
	,CAST(t.ramo_contable AS INTEGER)
	,CAST(t.ramo_prod AS VARCHAR(10))
	,CAST(right(t.unidad_negocios, 3) AS int) sucursal
	,CAST(t.unidad_negocios AS VARCHAR(10))
	,CAST(t.tipo_contrato AS VARCHAR(2))
	,CAST(t.cod_reasegurador AS INTEGER)
	,CAST(t.reasegurador AS VARCHAR(100))
	,CAST(t.corredor AS INTEGER)
	,CAST(t.contrato AS VARCHAR(20))
	,CAST(t.poliza AS INTEGER)
	,CAST(-t.ireembolso AS NUMERIC(34,6)) valor
	,CAST(-t.ireembolso_moncon AS NUMERIC(34,2)) valor_pesos
	,(CASE WHEN t.ireembolso <> 0 THEN t.ireembolso_moncon / t.ireembolso ELSE 0 END) trm_emision
from liberty.financiero.revaluo_reaseguro_3_reembolso t
where t.tipo_contrato = 'P'
and CAST(t.periodo_contable AS INTEGER) <= v_periodo

union all

select '4.Intereses s/ reservas'  fuente
	,'Depositos' Concepto
	,v_periodo periodo_contable_analisis
	,CAST(t.periodo_contable AS INTEGER)
	,CAST(t.compania AS VARCHAR(5))
	,CAST(t.ramo_contable AS INTEGER)
	,CAST(t.ramo_prod AS VARCHAR(10))
	,CAST(right(t.unidad_negocios, 3) AS int) sucursal
	,CAST(t.unidad_negocios AS VARCHAR(10))
	,CAST(t.tipo_contrato AS VARCHAR(2))
	,CAST(t.cod_reasegurador AS INTEGER)
	,CAST(t.reasegurador AS VARCHAR(100))
	,CAST(t.corredor AS INTEGER)
	,CAST(t.contrato AS VARCHAR(20))
	,CAST(t.poliza AS INTEGER)
	,CAST(-t.iinteres AS NUMERIC(34,6)) valor
	,CAST(-t.iinteres_moncon AS NUMERIC(34,2)) valor_pesos
	,(CASE WHEN t.iinteres <> 0 THEN t.iinteres_moncon / t.iinteres ELSE 0 END) trm_emision
from liberty.financiero.revaluo_reaseguro_3_reembolso t
where t.tipo_contrato = 'P'
and CAST(t.periodo_contable AS INTEGER) <= v_periodo

union all

select '5.Siniestros' fuente
	,'Cuenta corriente Siniestros' Concepto
	,v_periodo periodo_contable_analisis
	,CAST(t.periodo_contable AS INTEGER)
	,CAST(t.compania AS VARCHAR(5))
	,CAST(t.ramo_contable AS INTEGER)
	,CAST(t.ramo_prod AS VARCHAR(10))
	,CAST(t.sucursal AS INTEGER)
	,RIGHT('0' || CAST(t.compania AS VARCHAR(32)), 2)
    || RIGHT('00' || CAST(t.ramo_contable as varchar(3)), 3) 
    || RIGHT('00' || CAST(t.sucursal as varchar(3)), 3) as unidad_negocios
	,CAST(t.tipo_contrato AS VARCHAR(2))
	,CAST(t.cod_reasegurador AS INTEGER)
	,CAST(t.reasegurador AS VARCHAR(100))
	,CAST(t.corredor AS INTEGER)
	,CAST(t.contrato AS VARCHAR(20))
	,CAST(t.poliza AS INTEGER)
	,CAST(t.icesion AS NUMERIC(34,6)) valor
	,CAST(t.icesion_moncon AS NUMERIC(34,2)) valor_pesos
	,(CASE WHEN t.icesion <> 0 THEN t.icesion_moncon / t.icesion ELSE 0 END) trm_emision
from liberty.financiero.revaluo_reaseguro_4_siniestros t
where CAST(t.periodo_contable AS INTEGER) <= v_periodo

union all

select '45.Impuesto Retefuente' fuente
	,'Cuenta corriente'  Concepto
	,v_periodo periodo_contable_analisis
	,CAST(t.periodo_contable AS INTEGER)
	,CAST(t.compania AS VARCHAR(5))
	,CAST(t.ramo_contable AS INTEGER)
	,CAST(t.ramo_prod AS VARCHAR(10))
	,CAST(t.sucursal AS INTEGER)
	,RIGHT('0' || CAST(t.compania AS VARCHAR(32)), 2) 
    || RIGHT('00' || CAST(t.ramo_contable as varchar(3)), 3) 
    || RIGHT('00' || CAST(t.sucursal as varchar(3)), 3) as unidad_negocios
	,CAST(t.tipo_contrato AS VARCHAR(2))
	,CAST(t.cod_reasegurador AS INTEGER)
	,CAST(t.reasegurador AS VARCHAR(100))
	,CAST(t.corredor AS INTEGER)
	,CAST(t.contrato AS VARCHAR(20))
	,CAST(t.poliza AS INTEGER)
	,CAST(t.iretefu AS NUMERIC(34,6)) valor
	,CAST(t.iretefu_moncon AS NUMERIC(34,2)) valor_pesos
	,(CASE WHEN t.iretefu <> 0 THEN t.iretefu_moncon / t.iretefu ELSE 0 END) trm_emision
from liberty.financiero.revaluo_reaseguro_1_proporcional_facultativo t
where CAST(t.periodo_contable AS INTEGER) <= v_periodo

union all

select '3.Depositos' fuente
	,'Depositos' Concepto
	,v_periodo periodo_contable_analisis
	,CAST(t.periodo_contable AS INTEGER)
	,CAST(t.compania AS VARCHAR(5))
	,CAST(t.ramo_contable AS INTEGER)
	,CAST(t.ramo_prod AS VARCHAR(10))
	,CAST(t.sucursal AS INTEGER)
	,RIGHT('0' || CAST(t.compania AS VARCHAR(32)), 2) 
    || RIGHT('00' || CAST(t.ramo_contable as varchar(3)), 3) 
    || RIGHT('00' || CAST(t.sucursal as varchar(3)), 3) as unidad_negocios
	,CAST(t.tipo_contrato AS VARCHAR(2))
	,CAST(t.cod_reasegurador AS INTEGER)
	,CAST(t.reasegurador AS VARCHAR(100))
	,CAST(t.corredor AS INTEGER)
	,CAST(t.contrato AS VARCHAR(20))
	,CAST(t.poliza AS INTEGER)
	,CAST(t.ireserva AS NUMERIC(34,6)) valor
	,CAST(t.ireserva_moncon AS NUMERIC(34,2)) valor_pesos
	,(CASE WHEN t.ireserva <> 0 THEN t.ireserva_moncon / t.ireserva ELSE 0 END) trm_emision
from liberty.financiero.revaluo_reaseguro_1_proporcional_facultativo t
where CAST(t.periodo_contable AS INTEGER) <= v_periodo

union all

select '7.Retención s/ intereses' fuente
	,'Cuenta corriente' Concepto
	,v_periodo periodo_contable_analisis
	,CAST(t.periodo_contable AS INTEGER)
	,CAST(t.compania AS VARCHAR(5))
	,CAST(t.ramo_contable AS INTEGER)
	,CAST(t.ramo_prod AS VARCHAR(10))
	,CAST(right(t.unidad_negocios, 3) AS int) sucursal
	,CAST(t.unidad_negocios AS VARCHAR(10))
	,CAST(t.tipo_contrato AS VARCHAR(2))
	,CAST(t.cod_reasegurador AS INTEGER)
	,CAST(t.reasegurador AS VARCHAR(100))
	,CAST(t.corredor AS INTEGER)
	,CAST(t.contrato AS VARCHAR(20))
	,CAST(t.poliza AS INTEGER)
	,CAST(t.iretinteres AS NUMERIC(34,6)) valor
	,CAST(t.iretinteres_moncon AS NUMERIC(34,2)) valor_pesos
	,(CASE WHEN t.iretinteres <> 0 THEN t.iretinteres_moncon / t.iretinteres ELSE 0 END) trm_emision
from liberty.financiero.revaluo_reaseguro_3_reembolso t
where t.tipo_contrato = 'P'
and CAST(t.periodo_contable AS INTEGER) <= v_periodo

union all

select '1.Primas / 9.Primas anuladas' fuente
	,'Cuenta corriente' Concepto
	,v_periodo periodo_contable_analisis
	,CAST(t.periodo_contable AS INTEGER)
	,CAST(t.compania AS VARCHAR(5))
	,CAST(t.ramo_contable AS INTEGER)
	,CAST(t.ramo_prod AS VARCHAR(10))
	,CAST(t.sucursal AS INTEGER)
	,RIGHT('0' || CAST(t.compania AS VARCHAR(32)), 2) 
    || RIGHT('00' || CAST(t.ramo_contable as varchar(3)), 3) 
    || RIGHT('00' || CAST(t.sucursal as varchar(3)), 3) as unidad_negocios
	,CAST(t.tipo_contrato AS VARCHAR(2))
	,CAST(t.cod_reasegurador AS INTEGER)
	,CAST(t.reasegurador AS VARCHAR(100))
	,CAST(t.corredor AS INTEGER)
	,CAST(t.contrato AS VARCHAR(20))
	,CAST(t.poliza AS INTEGER)
	,CAST(-t.icesion AS NUMERIC(34,6)) valor
	,CAST(-t.icesion_moncon AS NUMERIC(34,2)) valor_pesos
	,(CASE WHEN t.icesion <> 0 THEN t.icesion_moncon / t.icesion ELSE 0 END) trm_emision
from liberty.financiero.revaluo_reaseguro_1_proporcional_facultativo t
where CAST(t.periodo_contable AS INTEGER) <= v_periodo;


/* Extraccion data_xl: cargada anteriormente desde Oracle IAXIS por SSIS. */
DROP TABLE IF EXISTS tmp_ipa15_data_xl;
CREATE TEMP TABLE tmp_ipa15_data_xl AS
SELECT concepto, periodo_contable_analisis, periodo_contable, cod_reasegurador, reasegurador, ramo_prod, contrato, valor, valor_pesos, trm_emision
FROM stg_liberty.middleware.revaluo_reaseguro_xl
WHERE periodo_carga = v_periodo
  AND periodo_contable_analisis = v_periodo;


/* Extraccion data_1: cargada anteriormente desde Oracle IAXIS por SSIS. */
DROP TABLE IF EXISTS tmp_ipa15_data_1;
CREATE TEMP TABLE tmp_ipa15_data_1 AS
SELECT concepto, periodo_contable_analisis, periodo_contable, cod_reasegurador, reasegurador, ramo_prod, corredor, tipo_contrato, contrato, valor, valor_pesos, trm_emision
FROM stg_liberty.middleware.revaluo_reaseguro_np_pg_tecnico
WHERE periodo_carga = v_periodo
  AND periodo_contable_analisis = v_periodo;

/*---------------------------------------------------------------------------
1.7.Generar tecnico Proporcional y Facultativo
---------------------------------------------------------------------------*/
DELETE FROM liberty.financiero.revaluo_reaseguros
WHERE CAST(periodo_contable_analisis AS INTEGER) = v_periodo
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
select v_periodo periodo_contable_analisis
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
	,v_fecha_proceso fecha_revaluo
	,round(cf.itasa, 2) trm_cierre
	,a.trm_emision
	,(CASE WHEN a.trm_emision = 0 THEN 0 ELSE CAST(CAST(a.valor_pesos AS DECIMAL(30,2)) / CAST(a.trm_emision AS DECIMAL(18,2)) AS DECIMAL(30,6)) * cf.itasa END) saldo_revaluado
	,(CASE WHEN a.trm_emision = 0 THEN 0 ELSE CAST(CAST(a.valor_pesos AS DECIMAL(30,2)) / CAST(a.trm_emision AS DECIMAL(18,2)) AS DECIMAL(30,6)) * cf.itasa - a.valor_pesos END) valor_revaluo
	,TIMEZONE('America/Bogota', CAST(GETDATE() AS TIMESTAMPTZ)) fecha_insercion
--select top 100 *
from tmp_ipa15_data a
left join liberty.as400.eco_tipocambio cf
	on CAST(cf.fcambio AS date) = v_fecha_proceso
where a.periodo_contable_analisis = v_periodo
union all
--Inserto solo depositos, quitando "4.Intereses s/ reservas"
select v_periodo periodo_contable_analisis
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
	,v_fecha_proceso fecha_revaluo
	,cf.itasa trm_cierre
	,a.trm_emision
	,(CASE WHEN a.trm_emision = 0 THEN 0 ELSE -(CAST(CAST(a.valor_pesos AS DECIMAL(30,2)) / CAST(a.trm_emision AS DECIMAL(18,2)) AS DECIMAL(30,6))) * cf.itasa END) saldo_revaluado
	,(CASE WHEN a.trm_emision = 0 THEN 0 ELSE -(CAST(CAST(a.valor_pesos AS DECIMAL(30,2)) / CAST(a.trm_emision AS DECIMAL(18,2)) AS DECIMAL(30,6)) * cf.itasa - a.valor_pesos) END) valor_revaluo
	,TIMEZONE('America/Bogota', CAST(GETDATE() AS TIMESTAMPTZ)) fecha_insercion
from tmp_ipa15_data a
left join liberty.as400.eco_tipocambio cf
	on CAST(cf.fcambio AS date) = v_fecha_proceso
where a.concepto = 'Depositos'
and a.fuente <> '4.Intereses s/ reservas'
and a.periodo_contable_analisis = v_periodo
;

/*---------------------------------------------------------------------------
1.8.Traer data de XL
---------------------------------------------------------------------------*/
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
select v_periodo periodo_contable_analisis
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
	,v_fecha_proceso fecha_revaluo
	,cf.itasa trm_cierre
	,a.trm_emision
	,CAST(CAST(a.valor_pesos AS DECIMAL(30,2)) / CAST(a.trm_emision AS DECIMAL(18,2)) AS DECIMAL(30,6)) * cf.itasa saldo_revaluado
	,CAST(CAST(a.valor_pesos AS DECIMAL(30,2)) / CAST(a.trm_emision AS DECIMAL(18,2)) AS DECIMAL(30,6)) * cf.itasa - a.valor_pesos valor_revaluo
	,TIMEZONE('America/Bogota', CAST(GETDATE() AS TIMESTAMPTZ)) fecha_insercion
from tmp_ipa15_data_xl a
/*join liberty.financiero.tasas_promedio_revaluo_reaseguros t
	on t.periodo_contable = a.periodo_contable
	and t.concepto ='XL'*/
left join liberty.as400.eco_tipocambio cf
	on CAST(cf.fcambio AS date) = v_fecha_proceso
;

/*---------------------------------------------------------------------------
1.9.Traer data de "Nuestro Pago Cuenta Corriente" y "Pagos Recibidos Cuenta Corriente"
---------------------------------------------------------------------------*/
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
	,v_fecha_proceso fecha_revaluo
	,cf.itasa trm_cierre
	--,t.trm_emision
	,a.trm_emision
	,CAST(CAST(a.valor_pesos AS DECIMAL(30,2)) / CAST(a.trm_emision AS DECIMAL(18,2)) AS DECIMAL(30,6)) * cf.itasa saldo_revaluado
	,CAST(CAST(a.valor_pesos AS DECIMAL(30,2)) / CAST(a.trm_emision AS DECIMAL(18,2)) AS DECIMAL(30,6)) * cf.itasa - a.valor_pesos valor_revaluo
	,TIMEZONE('America/Bogota', CAST(GETDATE() AS TIMESTAMPTZ)) fecha_insercion
from tmp_ipa15_data_1 a
left join liberty.as400.eco_tipocambio cf
	on CAST(cf.fcambio AS date) = v_fecha_proceso
;
/*===================================================================================
2.CALCULO INTERFAZ
===================================================================================*/
------------------------------------------------------------------------------------------
  --** Se consolida el tecnico por llave
  --** Se crea una llave de cuenta por los campos cuenta_origen, concepto y tipo_contrato.
  --select * from tmp_ipa15_tec_rea
------------------------------------------------------------------------------------------
DROP TABLE IF EXISTS tmp_ipa15_tec_rea;
CREATE TEMP TABLE tmp_ipa15_tec_rea AS
select periodo_contable_analisis
  , cuenta_origen
  , MIN(concepto) AS concepto
  --, ramo_prod
  --, contrato
  --, cod_reasegurador
  , tipo_contrato
  , case
      when CAST(cuenta_origen AS VARCHAR(20)) = '235000' and LOWER(concepto) = LOWER('Cuenta Corriente') and tipo_contrato = 'P' then 1
      when CAST(cuenta_origen AS VARCHAR(20)) = '235000' and LOWER(concepto) = LOWER('Cuenta Corriente') and tipo_contrato = 'F' then 2
      when CAST(cuenta_origen AS VARCHAR(20)) = '235000' and LOWER(concepto) = LOWER('Cuenta corriente Siniestros') and tipo_contrato = 'P' then 3
      when CAST(cuenta_origen AS VARCHAR(20)) = '235000' and LOWER(concepto) = LOWER('Cuenta corriente Siniestros') and tipo_contrato = 'F' then 4
      when CAST(cuenta_origen AS VARCHAR(20)) = '264005' and LOWER(concepto) = LOWER('Depositos') and tipo_contrato = 'P' then 5
      when CAST(cuenta_origen AS VARCHAR(20)) = '264005' and LOWER(concepto) = LOWER('Depositos') and tipo_contrato = 'F' then 6
      when CAST(cuenta_origen AS VARCHAR(20)) = '235000' and LOWER(concepto) = LOWER('PAGOS_SIN_XL') and tipo_contrato = 'XL' then 7
      when CAST(cuenta_origen AS VARCHAR(20)) = '235000' and LOWER(concepto) = LOWER('Nuestro Pago Cuenta Corriente') and tipo_contrato = 'P' then 8
      when CAST(cuenta_origen AS VARCHAR(20)) = '235000' and LOWER(concepto) = LOWER('Pagos Recibidos Cuenta Corriente') and tipo_contrato = 'P' then 9
      when CAST(cuenta_origen AS VARCHAR(20)) = '235000' and LOWER(concepto) = LOWER('Nuestro Pago Cuenta Corriente') and tipo_contrato = 'F' then 10
      when CAST(cuenta_origen AS VARCHAR(20)) = '235000' and LOWER(concepto) = LOWER('Pagos Recibidos Cuenta Corriente') and tipo_contrato = 'F' then 11
      else 99
    end as llave
  , sum(valor_revaluo) as valor_revaluo

from liberty.financiero.revaluo_reaseguros
where CAST(periodo_contable_analisis AS INTEGER) = v_periodo
group by periodo_contable_analisis
  , cuenta_origen
  , LOWER(concepto)
  --, ramo_prod
  --, contrato
  --, cod_reasegurador
  , tipo_contrato
  , case
      when CAST(cuenta_origen AS VARCHAR(20)) = '235000' and LOWER(concepto) = LOWER('Cuenta Corriente') and tipo_contrato = 'P' then 1
      when CAST(cuenta_origen AS VARCHAR(20)) = '235000' and LOWER(concepto) = LOWER('Cuenta Corriente') and tipo_contrato = 'F' then 2
      when CAST(cuenta_origen AS VARCHAR(20)) = '235000' and LOWER(concepto) = LOWER('Cuenta corriente Siniestros') and tipo_contrato = 'P' then 3
      when CAST(cuenta_origen AS VARCHAR(20)) = '235000' and LOWER(concepto) = LOWER('Cuenta corriente Siniestros') and tipo_contrato = 'F' then 4
      when CAST(cuenta_origen AS VARCHAR(20)) = '264005' and LOWER(concepto) = LOWER('Depositos') and tipo_contrato = 'P' then 5
      when CAST(cuenta_origen AS VARCHAR(20)) = '264005' and LOWER(concepto) = LOWER('Depositos') and tipo_contrato = 'F' then 6
      when CAST(cuenta_origen AS VARCHAR(20)) = '235000' and LOWER(concepto) = LOWER('PAGOS_SIN_XL') and tipo_contrato = 'XL' then 7
      when CAST(cuenta_origen AS VARCHAR(20)) = '235000' and LOWER(concepto) = LOWER('Nuestro Pago Cuenta Corriente') and tipo_contrato = 'P' then 8
      when CAST(cuenta_origen AS VARCHAR(20)) = '235000' and LOWER(concepto) = LOWER('Pagos Recibidos Cuenta Corriente') and tipo_contrato = 'P' then 9
      when CAST(cuenta_origen AS VARCHAR(20)) = '235000' and LOWER(concepto) = LOWER('Nuestro Pago Cuenta Corriente') and tipo_contrato = 'F' then 10
      when CAST(cuenta_origen AS VARCHAR(20)) = '235000' and LOWER(concepto) = LOWER('Pagos Recibidos Cuenta Corriente') and tipo_contrato = 'F' then 11
      else 99
    end
having sum(valor_revaluo) <> 0
;
------------------------------------------------------------------------------------------
  --** Se consolida la contabilidad de reaseguros desde que inicio el proceso.
  --** Se construye la misma llave de cuenta por los campos cuenta_origen, concepto y tipo_contrato.
  --select * from tmp_ipa15_cont_rea order by mdaag
------------------------------------------------------------------------------------------
DROP TABLE IF EXISTS tmp_ipa15_cont_rea;
CREATE TEMP TABLE tmp_ipa15_cont_rea AS
select 0 as mdrc --a.mdrc
  --, COALESCE(a.mdsul, a.mdsuc) as mdsul
  --, a.mdsuc
  , 10 as mdsul -- businessarea default
  , 10 as mdsuc -- businessarea default
  , CAST(NULL AS INTEGER) AS mdprt
  , a.mdss
  , v_periodo as mdpek
  , a.mdlt
  , CAST(a.mdco AS INTEGER) AS mdco
  , CAST(a.mdobj AS VARCHAR(10)) AS mdobj
  , case 
      when mdobj = '235000' and mdsct <> '0108' and CAST(NULLIF(TRIM(CAST(mdtco AS VARCHAR(32))), '') AS INTEGER) = 1 then '0102'
      when mdobj = '235000' and mdsct <> '0208' and CAST(NULLIF(TRIM(CAST(mdtco AS VARCHAR(32))), '') AS INTEGER) = 5 then '0202'
      when mdobj = '235000' and mdsct = '0108' and CAST(NULLIF(TRIM(CAST(mdtco AS VARCHAR(32))), '') AS INTEGER) = 1 then '0108'
      when mdobj = '235000' and mdsct = '0208' and CAST(NULLIF(TRIM(CAST(mdtco AS VARCHAR(32))), '') AS INTEGER) = 5 then '0208'
      when mdobj = '264005' and CAST(NULLIF(TRIM(CAST(mdtco AS VARCHAR(32))), '') AS INTEGER) = 1 then '0102'
      when mdobj = '264005' and CAST(NULLIF(TRIM(CAST(mdtco AS VARCHAR(32))), '') AS INTEGER) = 5 then '0202'
      when mdobj = '235000' and mdsct = '0404' then '0404'
      else '999'
    end as mdsct
  , a.mdmcu
  , a.mdcrcd
  --, a.mdare
  , a.mdrea
  , CAST(NULL AS INTEGER) AS mdcon
  , CAST(NULLIF(TRIM(CAST(a.mdtco AS VARCHAR(32))), '') AS INTEGER) AS mdtco
  , sum((CASE WHEN mdnat = 'H' THEN -1 ELSE 1 END) * CAST(mdaag AS numeric(18, 0))) as mdaag
  , case
      when mdobj = '235000' and mdsct <> '0108' and CAST(NULLIF(TRIM(CAST(mdtco AS VARCHAR(32))), '') AS INTEGER) = 1 then 1
      when mdobj = '235000' and mdsct <> '0208' and CAST(NULLIF(TRIM(CAST(mdtco AS VARCHAR(32))), '') AS INTEGER) = 5 then 2
      when mdobj = '235000' and mdsct = '0108' and CAST(NULLIF(TRIM(CAST(mdtco AS VARCHAR(32))), '') AS INTEGER) = 1 then 3
      when mdobj = '235000' and mdsct = '0208' and CAST(NULLIF(TRIM(CAST(mdtco AS VARCHAR(32))), '') AS INTEGER) = 5 then 4
      when mdobj = '264005' and CAST(NULLIF(TRIM(CAST(mdtco AS VARCHAR(32))), '') AS INTEGER) = 1 then 5
      when mdobj = '264005' and CAST(NULLIF(TRIM(CAST(mdtco AS VARCHAR(32))), '') AS INTEGER) = 5 then 6
      when mdobj = '235000' and mdsct = '0404' then 7
      else 99
    end as llave
  , CAST(NULL AS INTEGER) AS mdmod
  , CAST(NULL AS INTEGER) AS mdtmp
  , CAST(NULL AS INTEGER) AS mdtcn
  , CAST(NULL AS INTEGER) AS mdcen

from liberty.middleware.reaseguro_iaxis a
where CAST(mdpek AS INTEGER) between 202603 and v_periodo
and CAST(mdprt AS VARCHAR(64)) in (select distinct CAST(ramo_prod AS VARCHAR(64)) from liberty.financiero.revaluo_reaseguros where CAST(periodo_contable_analisis AS INTEGER) = v_periodo)
and mddct = 'YI' 
and case
      when mdobj = '235000' and mdsct <> '0108' and CAST(NULLIF(TRIM(CAST(mdtco AS VARCHAR(32))), '') AS INTEGER) = 1 then 1
      when mdobj = '235000' and mdsct <> '0208' and CAST(NULLIF(TRIM(CAST(mdtco AS VARCHAR(32))), '') AS INTEGER) = 5 then 2
      when mdobj = '235000' and mdsct = '0108' and CAST(NULLIF(TRIM(CAST(mdtco AS VARCHAR(32))), '') AS INTEGER) = 1 then 3
      when mdobj = '235000' and mdsct = '0208' and CAST(NULLIF(TRIM(CAST(mdtco AS VARCHAR(32))), '') AS INTEGER) = 5 then 4
      when mdobj = '264005' and CAST(NULLIF(TRIM(CAST(mdtco AS VARCHAR(32))), '') AS INTEGER) = 1 then 5
      when mdobj = '264005' and CAST(NULLIF(TRIM(CAST(mdtco AS VARCHAR(32))), '') AS INTEGER) = 5 then 6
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
      when mdobj = '235000' and mdsct <> '0108' and CAST(NULLIF(TRIM(CAST(mdtco AS VARCHAR(32))), '') AS INTEGER) = 1 then '0102'
      when mdobj = '235000' and mdsct <> '0208' and CAST(NULLIF(TRIM(CAST(mdtco AS VARCHAR(32))), '') AS INTEGER) = 5 then '0202'
      when mdobj = '235000' and mdsct = '0108' and CAST(NULLIF(TRIM(CAST(mdtco AS VARCHAR(32))), '') AS INTEGER) = 1 then '0108'
      when mdobj = '235000' and mdsct = '0208' and CAST(NULLIF(TRIM(CAST(mdtco AS VARCHAR(32))), '') AS INTEGER) = 5 then '0208'
      when mdobj = '264005' and CAST(NULLIF(TRIM(CAST(mdtco AS VARCHAR(32))), '') AS INTEGER) = 1 then '0102'
      when mdobj = '264005' and CAST(NULLIF(TRIM(CAST(mdtco AS VARCHAR(32))), '') AS INTEGER) = 5 then '0202'
      when mdobj = '235000' and mdsct = '0404' then '0404'
      else '999'
    end
  , a.mdmcu
  , a.mdcrcd
  , a.mdrea
  , a.mdtco
  , case
      when mdobj = '235000' and mdsct <> '0108' and CAST(NULLIF(TRIM(CAST(mdtco AS VARCHAR(32))), '') AS INTEGER) = 1 then 1
      when mdobj = '235000' and mdsct <> '0208' and CAST(NULLIF(TRIM(CAST(mdtco AS VARCHAR(32))), '') AS INTEGER) = 5 then 2
      when mdobj = '235000' and mdsct = '0108' and CAST(NULLIF(TRIM(CAST(mdtco AS VARCHAR(32))), '') AS INTEGER) = 1 then 3
      when mdobj = '235000' and mdsct = '0208' and CAST(NULLIF(TRIM(CAST(mdtco AS VARCHAR(32))), '') AS INTEGER) = 5 then 4
      when mdobj = '264005' and CAST(NULLIF(TRIM(CAST(mdtco AS VARCHAR(32))), '') AS INTEGER) = 1 then 5
      when mdobj = '264005' and CAST(NULLIF(TRIM(CAST(mdtco AS VARCHAR(32))), '') AS INTEGER) = 5 then 6
      when mdobj = '235000' and mdsct = '0404' then 7
      else 99
    end
having sum((CASE WHEN mdnat = 'H' THEN -1 ELSE 1 END) * CAST(mdaag AS numeric(18, 0))) <> 0
;

/* Extraccion cont_rea_np_pg: cargada anteriormente desde Oracle IAXIS por SSIS. */
DROP TABLE IF EXISTS tmp_ipa15_cont_rea_np_pg;
CREATE TEMP TABLE tmp_ipa15_cont_rea_np_pg AS
SELECT mdrc, mdsul, mdsuc, mdco, mdobj, mdsct, mdtco, mdpek, mdaag, llave
FROM stg_liberty.middleware.revaluo_reaseguro_np_pg_contable
WHERE periodo_carga = v_periodo
  AND mdpek = v_periodo;

------------------------------------------------------------------------------------------
  --** Consolidacion de bases contables
  --select * from tmp_ipa15_cont_rea_consolidado
------------------------------------------------------------------------------------------
DROP TABLE IF EXISTS tmp_ipa15_cont_rea_consolidado;
CREATE TEMP TABLE tmp_ipa15_cont_rea_consolidado AS
select mdrc, mdsul, mdsuc, mdprt, mdmod, mdss, mdpek, mdlt
  , mdco, mdobj, mdsct, mdtmp, mdmcu, mdcrcd, mdrea
  , mdcon, mdtco, mdtcn, mdcen, mdaag, llave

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
    , RIGHT('0' || CAST(mdco AS VARCHAR(32)), 2)
      || RIGHT('00' || CAST(mdrc as varchar(3)), 3) 
      || RIGHT('00' || CAST(mdsul as varchar(3)), 3) mdmcu
    , mdcrcd
    , CAST(mdrea AS VARCHAR(64)) AS mdrea
    , mdcon
    , mdtco
    , mdtcn
    , mdcen
    , mdaag
    , llave 
  from tmp_ipa15_cont_rea
  union all
  select mdrc
    , mdsul
    , mdsuc
    , CAST(NULL AS INTEGER) AS mdprt
    , CAST(NULL AS INTEGER) AS mdmod
    , 'NCREA' mdss
    , mdpek
    , 'AL' mdlt
    , mdco
    , mdobj
    , mdsct
    , CAST(NULL AS INTEGER) AS mdtmp
    , RIGHT('0' || CAST(mdco AS VARCHAR(32)), 2)
      || RIGHT('00' || CAST(mdrc as varchar(3)), 3) 
      || RIGHT('00' || CAST(mdsul as varchar(3)), 3) mdmcu
    , 'COP' mdcrcd
    , CAST(NULL AS VARCHAR(64)) AS mdrea
    , CAST(NULL AS INTEGER) AS mdcon
    , mdtco
    , CAST(NULL AS INTEGER) AS mdtcn
    , CAST(NULL AS INTEGER) AS mdcen
    , mdaag
    , llave
  from tmp_ipa15_cont_rea_np_pg
  ) a;

------------------------------------------------------------------------------------------
  --** Se realiza el reparto proporcional del revaluo que se encuentra en el Tecnico entre el detalle de la contabilidad.
  --select * from tmp_ipa15_ponderado_revaluo
  --select * from tmp_ipa15_cont_rea_consolidado
------------------------------------------------------------------------------------------
DROP TABLE IF EXISTS tmp_ipa15_ponderado_revaluo;
CREATE TEMP TABLE tmp_ipa15_ponderado_revaluo AS
with base as (
  select c.*
    , a.valor_revaluo
    , b.mdaag as mdaag_consolidado
    , a.llave as llave_tecnico
    , case 
        when COALESCE(b.mdaag, 0) = 0 then null
        else CAST(CAST(c.mdaag AS DECIMAL(28,4)) / CAST(b.mdaag AS DECIMAL(28,4)) AS DECIMAL(28,6))
      end as peso
  from tmp_ipa15_tec_rea a
  left outer join (
    select mdprt, mdcon, llave
      , sum(mdaag) as mdaag
    from tmp_ipa15_cont_rea_consolidado
    group by mdprt, mdcon, llave
  ) b
    on a.llave = b.llave
  left outer join tmp_ipa15_cont_rea_consolidado c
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
        over (partition by llave_tecnico order by peso desc NULLS LAST, mdrc NULLS FIRST, mdsuc NULLS FIRST, mdsct NULLS FIRST) as rn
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

from repartido r;
  --** Se configuran la naturaleza, cuentas y subcuentas principales y de contrapartida
  --** Se realiza la configuracion de acuerdo al valor si es negativo o positivo y la llave
------------------------------------------------------------------------------------------
DROP TABLE IF EXISTS tmp_ipa15_dist_revaluo;
CREATE TEMP TABLE tmp_ipa15_dist_revaluo AS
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
  , CAST('' AS VARCHAR(1)) as mddl1
  , a.mdrea
  , a.mdcon
  , a.mdtco
  , a.mdtcn
  , a.mdcen
  , sum(a.mdaag_revaluo) as mdaag
  , (CASE WHEN sum(a.mdaag_revaluo) < 0 THEN 'H' ELSE 'D' END) as mdnat_origen
  , (CASE WHEN sum(a.mdaag_revaluo) < 0 THEN 'D' ELSE 'H' END) as mdnat_revaluo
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

--select *
from tmp_ipa15_ponderado_revaluo a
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
  , a.mdcen;

  --** Se registra la información en la tabla final del proceso de revaluo reaseguros
------------------------------------------------------------------------------------------
delete from liberty.middleware.base_revaluo_reaseguros_h
where CAST(mdpek AS INTEGER) = v_periodo;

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
  , TIMEZONE('America/Bogota', CAST(GETDATE() AS TIMESTAMPTZ)) as fecha_cargue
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
from tmp_ipa15_dist_revaluo a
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
from tmp_ipa15_dist_revaluo a
) b;

/* Validaciones del procedimiento original. Informativas: no cambia la
   regla original (el SQL Server devolvia resultsets; no abortaba por ellos). */
SELECT COUNT(*) INTO v_grupos_diferencia
FROM (
    SELECT llave_tecnico
    FROM tmp_ipa15_ponderado_revaluo
    GROUP BY llave_tecnico
    HAVING ABS(MAX(ROUND(valor_revaluo, 0)) - SUM(mdaag_revaluo)) > 0
) q;

SELECT COUNT(*) INTO v_grupos_peso
FROM (
    SELECT llave_tecnico
    FROM tmp_ipa15_ponderado_revaluo
    GROUP BY llave_tecnico
    HAVING ABS(SUM(peso) - 1) > 0.0001
) q;

SELECT COUNT(*) INTO v_grupos_sin_peso
FROM (
    SELECT llave_tecnico
    FROM tmp_ipa15_ponderado_revaluo
    GROUP BY llave_tecnico
    HAVING COUNT(peso) = 0 AND MAX(valor_revaluo) <> 0
) q;

SELECT COUNT(*),
       COALESCE(SUM(CASE WHEN mdaag_revaluo IS NULL THEN 1 ELSE 0 END),0),
       COALESCE(SUM(CASE WHEN mdaag_revaluo <> ROUND(mdaag_revaluo, 0) THEN 1 ELSE 0 END),0)
  INTO v_filas, v_nulas, v_no_enteros
FROM tmp_ipa15_ponderado_revaluo;

RAISE INFO 'IPA-15: grupos descuadrados %, grupos peso distinto 1 %, grupos sin peso %',
        v_grupos_diferencia, v_grupos_peso, v_grupos_sin_peso;
RAISE INFO 'IPA-15: filas %, valores nulos %, montos no enteros %', v_filas, v_nulas, v_no_enteros;
RAISE INFO 'IPA-15: calculo finalizado. Periodo %', v_periodo;

END;
$$ LANGUAGE plpgsql;

-- Ejecutar conectado a LIBERTY, despues de confirmar las cargas previas.
-- CALL middleware.pro_dwh_revaluo_reaseguro_dia();
