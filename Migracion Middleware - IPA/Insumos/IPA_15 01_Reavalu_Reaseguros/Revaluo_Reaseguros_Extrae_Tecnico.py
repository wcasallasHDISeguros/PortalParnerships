# -*- coding: utf-8 -*-
r"""
IPA-15 Revaluo Reaseguros 1 - Task 15_0 Extrae Data Tecnica.
Migracion SQL Server -> Redshift (HDI Colombia / Kibernum).

- El periodo se obtiene de stg_liberty.middleware.reaseguro_iaxis,
  la misma fuente que usa PRO_DWH_REVALUO_REASEGURO_DIA.
- Se exige un unico periodo contable valido; no se usa fecha del sistema.
<<<<<<< HEAD
- Consultas Oracle IAXIS de la ultima version recibida, incluidos sus nuevos
  filtros de contratos y productos y columnas originales
  sin cambios. Se adapta la conexion Oracle y la conexion y DML de destino a Redshift.
=======
- Consultas Oracle IAXIS de la ultima version recibida (DG), incluidos sus nuevos
  filtros de contratos y productos y columnas originales
  sin cambios. Solo se reemplaza la conexion y DML de destino por Redshift.
>>>>>>> 25ac82125baf432044b6a9e6089b5c46eba1a779
- Se conserva el DELETE por periodo antes del INSERT, con una transaccion
  para las tres extracciones: si alguna falla, se revierte todo el cargue.
- No incluye la migracion de los OPENQUERY del SP (task 15_1).

Configuracion:
  RS_PASSWORD se define directamente en el bloque de conexion, como en Payroll.
  La conexion y TABLA_STG siguen el patron de IPA_Lee_COPayroll.py: dbname=liberty
  y nombre calificado de tres partes para leer staging.
<<<<<<< HEAD
  IAXIS usa las credenciales de la seccion "cnx bd ora iaxis" del archivo
  %USERPROFILE%\.python\config.json, con python-oracledb en modo Thick.
  Conexion directa por host, puerto y SID: no requiere alias TNS.

Prueba de solo lectura: python Revaluo_Reaseguros_Extrae_Tecnico_Redshift_v5.py --solo-periodo
=======
  IAXIS conserva el archivo %USERPROFILE%\.python\config.json y la seccion
  "cnx bd ora iaxis dg" de la ultima version recibida.
  Si cx_Oracle no esta instalado, se usa python-oracledb con el cliente Oracle
  de 64 bits (ORACLE_CLIENT_LIB_DIR permite cambiar la ruta). Para un alias TNS,
  debe estar configurado el directorio de Oracle Net (TNS_ADMIN si aplica).

Prueba de solo lectura: python Revaluo_Reaseguros_Extrae_Tecnico_Redshift_v4.py --solo-periodo
>>>>>>> 25ac82125baf432044b6a9e6089b5c46eba1a779
"""

import argparse
import json
import os
from contextlib import closing
from pathlib import Path

import psycopg2
from psycopg2.extras import execute_values

RS_HOST = 'corshftanltc-dprogramp.hdicolombia.com.co'
RS_PORT = 9519
RS_DB = 'liberty'
RS_USER = 'liberty_wh_user'
RS_PASSWORD = 'Liberty@321user'

TABLA_STG = 'stg_liberty.middleware.reaseguro_iaxis'
LOTE = 500

#-----------------------------------------------------------------------------------------------
# 1. Conexiones
#-----------------------------------------------------------------------------------------------
def conectar():
    if not RS_PASSWORD:
        raise RuntimeError("Configurar RS_PASSWORD en el bloque de conexion.")
    cnx = psycopg2.connect(
        host=RS_HOST,
        port=RS_PORT,
        dbname=RS_DB,
        user=RS_USER,
        password=RS_PASSWORD,
        sslmode="require",
        connect_timeout=30,
    )
    cnx.autocommit = False  # Se conserva la transaccion de las tres cargas.
    return cnx


def p_conexion_ora():
<<<<<<< HEAD
    import oracledb

    path = Path(os.environ["USERPROFILE"]) / ".python" / "config.json"
    with path.open(encoding="utf-8-sig") as f:
        data = json.load(f)["cnx bd ora iaxis"]
    oracledb.init_oracle_client(
        lib_dir=r"C:\app\client_64\WINDOWS.X64_193000_client_home\bin"
    )
    # Conservar precision de importes Oracle NUMBER en la carga.
    oracledb.defaults.fetch_decimals = True
    return oracledb.connect(
        user=data["user"], password=data["pwd"],
        host="iaxisdbprodro.hdicolombia.com.co", port=5961, sid="cosiaxis"
    )


def obtener_periodo(cnx_rs):
    """Unico periodo disponible en staging, antes de ejecutar cualquier DELETE."""
    with cnx_rs.cursor() as cursor:
        cursor.execute(f"""
            SELECT DISTINCT CAST(mdpek AS INTEGER) AS periodo_contable
            FROM {TABLA_STG}
            WHERE mdpek IS NOT NULL
            ORDER BY 1
        """)
        periodos = [fila[0] for fila in cursor.fetchall()]

=======
    path = Path(os.environ["USERPROFILE"]) / ".python" / "config.json"
    with path.open(encoding="utf-8-sig") as f:
        data = json.load(f)["cnx bd ora iaxis dg"]

    # Se conserva la configuracion Oracle del proceso original.
    # python-oracledb permite ejecutar el mismo SQL en Python 3.12.
    try:
        import cx_Oracle
    except ImportError:
        import oracledb
        lib_dir = os.environ.get(
            "ORACLE_CLIENT_LIB_DIR",
            r"C:\app\client_64\WINDOWS.X64_193000_client_home\bin"
        )
        config_dir = os.environ.get("TNS_ADMIN")
        if config_dir:
            oracledb.init_oracle_client(lib_dir=lib_dir, config_dir=config_dir)
        else:
            oracledb.init_oracle_client(lib_dir=lib_dir)
        return oracledb.connect(user=data["user"], password=data["pwd"], dsn=data["dsn"])
    else:
        return cx_Oracle.connect(data["user"], data["pwd"], data["dsn"], encoding="UTF-8")


def obtener_periodo(cnx_rs):
    """Unico periodo disponible en staging, antes de ejecutar cualquier DELETE."""
    with cnx_rs.cursor() as cursor:
        cursor.execute(f"""
            SELECT DISTINCT CAST(mdpek AS INTEGER) AS periodo_contable
            FROM {TABLA_STG}
            WHERE mdpek IS NOT NULL
            ORDER BY 1
        """)
        periodos = [fila[0] for fila in cursor.fetchall()]

>>>>>>> 25ac82125baf432044b6a9e6089b5c46eba1a779
    if len(periodos) != 1:
        raise RuntimeError(
            "IPA-15: se esperaba un unico periodo contable en "
            f"{TABLA_STG}; "
            f"se encontraron {len(periodos)}: {periodos}. "
            "Validar la carga del IPA-07 antes de continuar."
        )

    periodo = periodos[0]
    if not 100001 <= periodo <= 999912 or not 1 <= periodo % 100 <= 12:
        raise RuntimeError(f"IPA-15: periodo contable invalido: {periodo}. Se espera YYYYMM.")
    return periodo


#----------------------------------------------------------------------
# 2. Ejecutar queries de lectura e insercion
#----------------------------------------------------------------------
def p_lee_inserta(cnx_ora, cnx_sql, sql_ora, sql_sql, sql_sql_t):
    with closing(cnx_ora.cursor()) as cursor_ora, cnx_sql.cursor() as cursor_sql:
        cursor_ora.arraysize = LOTE
        cursor_ora.execute("alter session set current_schema = AXIS")
        cursor_ora.execute(sql_ora)

        # DELETE por periodo; se confirma solo al finalizar las tres cargas.
        cursor_sql.execute(sql_sql_t)
        eliminados = cursor_sql.rowcount
        cargados = 0
        while True:
            filas = cursor_ora.fetchmany(LOTE)
            if not filas:
                break
            execute_values(cursor_sql, sql_sql, filas, page_size=LOTE)
            cargados += len(filas)
            if cargados % 5000 == 0:
                print(f"Registros cargados: {cargados}", flush=True)

        print(f"Eliminados del periodo: {eliminados}; cargados: {cargados}", flush=True)


#-----------------------------------------------------------------------------------------------
# 3.1.Consulta 1 Proporcional
#-----------------------------------------------------------------------------------------------
def p_1_proporcional_facultativo(cnx_ora, cnx_sql, periodo):
    print('\n\n Consulta 1 Proporcional \n')
    sql_ora = """
    SELECT @periodo periodo_contable
        ,DECODE(axis.PAC_CUADRE_ADM.F_ES_VIDA(m.SSEGURO), 1, '02', '01') compania
        ,axis.PAC_ADM.F_CNVPRODGARAN_EXT(m.SPRODUC, dt.CGARANT) RAMO_CONTABLE
        ,m.sproduc ramo_prod
        ,(CASE
            WHEN NVL(axis.f_parproductos_v (m.SPRODUC, 'PART_LIU'), 0) = 1 AND NVL(axis.pac_cesionesrea.f_contrato_liu ( dt.SCONTRA), 0) = 1
                THEN '219'
            ELSE SUBSTR (axis.PAC_REDCOMERCIAL.F_BUSCA_PADRE (12, NVL(AC.CAGENTE, dt.CAGENTE), NULL, TRUNC (M.FMOVIMI)), -3)
        END) SUCURSAL
        ,dt.tipo_contrato
        ,dt.cod_reasegurador
        ,dt.reasegurador
        ,dt.corredor
        ,dt.scontra contrato
        ,dt.npoliza poliza
        ,dt.nrecibo recibo
        ,axis.PAC_CORRETAJE.f_impcor_agente_liu_dec (12, NVL (dt.icesion, 0), AC.CAGENTE,dt.SSEGURO, dt.NMOVIMI, dt.SCONTRA,6) icesion
        ,axis.PAC_CORRETAJE.f_impcor_agente_liu (12, NVL (dt.icesion_moncon, 0), AC.CAGENTE, dt.SSEGURO, dt.NMOVIMI, dt.SCONTRA)  icesion_moncon
        ,axis.PAC_CORRETAJE.f_impcor_agente_liu_dec (12, NVL (dt.icomisi, 0), AC.CAGENTE, dt.SSEGURO, dt.NMOVIMI, dt.SCONTRA,6)   icomisi
        ,axis.PAC_CORRETAJE.f_impcor_agente_liu (12, NVL (dt.icomisi_moncon, 0), AC.CAGENTE, dt.SSEGURO, dt.NMOVIMI, dt.SCONTRA)  icomisi_moncon
        ,axis.PAC_CORRETAJE.f_impcor_agente_liu_dec (12, NVL (dt.ireserva, 0), AC.CAGENTE, dt.SSEGURO, dt.NMOVIMI, dt.SCONTRA,6)  ireserva
        ,axis.PAC_CORRETAJE.f_impcor_agente_liu (12, NVL (dt.ireserva_moncon, 0), AC.CAGENTE, dt.SSEGURO, dt.NMOVIMI, dt.SCONTRA)  ireserva_moncon
        ,axis.PAC_CORRETAJE.f_impcor_agente_liu_dec (12, NVL (dt.iretefu, 0), AC.CAGENTE, dt.SSEGURO, dt.NMOVIMI, dt.SCONTRA,6)  iretefu
        ,axis.PAC_CORRETAJE.f_impcor_agente_liu (12, NVL (dt.iretefu_moncon, 0), AC.CAGENTE, dt.SSEGURO, dt.NMOVIMI, dt.SCONTRA)  iretefu_moncon
    FROM (
            SELECT d.*
                ,case when d.ctramo <> 5 then 'P' else 'F' end tipo_contrato
                ,c.ccompani cod_reasegurador
                ,c.tcompani reasegurador
                ,(SELECT ccorred FROM axis.CUADROCES a WHERE a.scontra = d.scontra AND a.nversio = d.nversio AND a.ctramo = d.ctramo AND a.ccompani = d.ccompani) CORREDOR
                ,(
                    SELECT MAX(NMOVIMI)
                    FROM axis.AGE_CORRETAJE
                    WHERE SSEGURO = D.SSEGURO
                    AND NMOVIMI <= D.NMOVIMI
                ) NMOV_CORRETAJE
            FROM axis.detreaseguro d 
            join axis.companias c
                on d.ccompani = c.ccompani
            WHERE to_char(d.fcierre, 'YYYYMM') = '@periodo'
            AND d.sproces = (select a.sproces from axis.cierres a where a.ctipo = 4 and to_char(a.fperfin, 'YYYYMM') = @periodo)
            AND d.scontra in (
				select distinct g.scontra
				from axis.agr_contratos g
				join axis.codicontratos c 
					on c.scontra = g.scontra
				join axis.productos a
					on a.cramo = g.cramo
				where a.sproduc not in (6006, 6008)
				and a.cdivisa = 6
				and c.ctiprea = 1
                
                union all
                
                select 0 scontra
                from dual
			)	
            AND d.cgenera <> 2
        ) dt
        ,(
            SELECT s.sproduc
                ,m2.FMOVIMI
                ,m2.FEFECTO
                ,m2.NMOVIMI
                ,m2.SSEGURO
                ,m2.FEMISIO
            FROM axis.MOVSEGURO m2
            INNER JOIN axis.seguros s 
                ON s.sseguro = m2.sseguro 
                AND s.sproduc in (select a.sproduc ramo_prod from axis.productos a where a.sproduc not in (6006, 6008) and a.cdivisa = 6)
        ) M
        ,axis.AGE_CORRETAJE AC
    WHERE m.sseguro = dt.sseguro
    AND M.NMOVIMI = dt.NMOVIMI
    and ac.sseguro(+) = dt.sseguro
    AND AC.NMOVIMI(+) = dt.NMOV_CORRETAJE
    """

    sql_sql_t = "DELETE FROM liberty.financiero.revaluo_reaseguro_1_proporcional_facultativo WHERE periodo_contable = @periodo"

    sql_sql = """
    insert into liberty.financiero.revaluo_reaseguro_1_proporcional_facultativo (
        periodo_contable
        ,compania
        ,ramo_contable
        ,ramo_prod
        ,sucursal
        ,tipo_contrato
        ,cod_reasegurador
        ,reasegurador
        ,corredor
        ,contrato
        ,poliza
        ,recibo
        ,icesion
        ,icesion_moncon
        ,icomisi
        ,icomisi_moncon
        ,ireserva
        ,ireserva_moncon
        ,iretefu
        ,iretefu_moncon
    )
    VALUES %s
    """

    p_lee_inserta(cnx_ora, cnx_sql, sql_ora.replace('@periodo', str(periodo)), sql_sql.replace('@periodo', str(periodo)), sql_sql_t.replace('@periodo', str(periodo)))

#-----------------------------------------------------------------------------------------------
# 3.2.Consulta 3 Reembolso
#-----------------------------------------------------------------------------------------------
def p_3_reembolso(cnx_ora, cnx_sql, periodo):
    print('\n\n Consulta 3 reembolso\n')
    sql_ora = """
    WITH temp AS (
        SELECT S.SSEGURO
            ,r.sproces_rea
            ,r.nriesgo
            ,R.NRECIBO
            ,R.NMOVIMI
            ,R.CGARANT
            ,DECODE(PAC_CUADRE_ADM.F_ES_VIDA(S.SSEGURO), 1, '02', '01') COMPANIA
            ,PAC_ADM.F_CNVPRODGARAN_EXT(S.SPRODUC, R.CGARANT) RAMO_CONTABLE
            ,R.UNEGOCIO
            ,PAC_PARAMETROS.F_PARGARANPRO_N(S.SPRODUC, S.CACTIVI,DECODE(R.CGARANT,0,-1,NVL(R.CGARANT, -1)), 'TIPO_CUENTA_CONTA') CPARGAR
            ,R.SCONTRA
            ,R.NVERSIO
            ,R.CTRAMO
            ,R.SFACULT
            ,R.CGENERA
            ,r.ccompani cod_reasegurador
            ,c.tcompani reasegurador
            ,(SELECT ccorred FROM axis.CUADROCES a WHERE a.scontra = r.scontra AND a.nversio = r.nversio AND a.ctramo = r.ctramo AND a.ccompani = r.ccompani) corredor
            ,c.ctipcom
            ,PAC_CORRETAJE.f_impcor_agente_liu_dec(12, NVL (r.IREEMBOLSO, 0), AC.CAGENTE, r.SSEGURO, r.NMOVIMI, r.SCONTRA, 6)  IREEMBOLSO
            ,PAC_CORRETAJE.f_impcor_agente_liu (12, NVL (r.IREEMBOLSO_MONCON, 0), AC.CAGENTE, r.SSEGURO, r.NMOVIMI, r.SCONTRA)  IREEMBOLSO_MONCON
            ,round(PAC_CORRETAJE.f_impcor_agente_liu_dec (12, NVL (r.IREEMBOLSO, 0), AC.CAGENTE, r.SSEGURO, r.NMOVIMI, r.SCONTRA, 6)*pintres/100,4)  IINTERES
            ,f_round(PAC_CORRETAJE.f_impcor_agente_liu (12, NVL (r.IREEMBOLSO_MONCON, 0), AC.CAGENTE, r.SSEGURO, r.NMOVIMI, r.SCONTRA)*pintres/100,4)  IINTERES_moncon
            ,round(PAC_CORRETAJE.f_impcor_agente_liu_dec (12, NVL (r.IREEMBOLSO, 0), AC.CAGENTE, r.SSEGURO, r.NMOVIMI, r.SCONTRA, 6)*pintres/100,4)* NVL(pimpint,0)/100 IRETINTERES --  retencion a cierre actual
            ,round(PAC_CORRETAJE.f_impcor_agente_liu (12, NVL (r.IREEMBOLSO_MONCON, 0), AC.CAGENTE, r.SSEGURO, r.NMOVIMI, r.SCONTRA)*pintres/100,4)* NVL(pimpint,0)/100 IRETINTERES_MONCON
            ,S.SPRODUC
            ,S.CRAMO
            ,S.CACTIVI
            ,NVL(AC.CAGENTE, r.CAGENTE) cagente_corretaje
            ,r.cagente
            ,S.CAGRPRO
            ,S.NPOLIZA
            ,S.NCERTIF
            ,PP.SNIP TERCERO
            ,c.cafili cafili
            ,c.ccasamat ccasamat -- JMG - 0051528 Se agregan nuevos campos reaseguro
            ,R.FCIERRE
            ,PR.CDIVISA DIVISA_PROD
            ,(SELECT CMONEDA FROM CODICONTRATOS WHERE SCONTRA = R.SCONTRA) MONEDA_CONTRATO
            ,CRESREA
            ,CGENERA30
            ,SUMA_ANUL
            ,DECODE(ANYO_CES, ANYO_CONTAB, 1,DECODE(GREATEST(ANYO_CES, ANYO_CONTAB),ANYO_CONTAB,-1,2)) ANYO_CES_ACTUAL
            ,fefecto_ces
            ,fvencim_ces
            ,sproces
            ,pintres
        FROM (
                SELECT SSEGURO
                    ,nriesgo
                    ,NRECIBO
                    ,NSINIES
                    ,SIDEPAG
                    ,NMOVIMI
                    ,CGARANT
                    ,UNEGOCIO
                    ,SCONTRA
                    ,NVERSIO
                    ,CTRAMO
                    ,SFACULT
                    ,CGENERA
                    ,CCOMPANI
                    ,CAGENTE
                    ,(SELECT MAX(NMOVIMI) FROM AGE_CORRETAJE WHERE SSEGURO = DT.SSEGURO AND NMOVIMI <= DT.NMOVIMI) NMOV_CORRETAJE
                    ,FCIERRE
                    ,(
                        SELECT NVL(CES.CRESREA,-1) 
                        FROM cuafacul cua
                            ,cuacesfac ces
                        WHERE dt.scontra = cua.scontra
                        AND dt.nversio = cua.nversio
                        AND ces.sfacult = cua.sfacult
                        AND ces.sfacult = dt.sfacult
                        AND ces.ccompani = dt.ccompani
                        AND dt.ctramo = 5
                    ) CRESREA
                    ,0 CGENERA30
                    ,TO_CHAR(DT.FEFECTO,'YYYY') ANYO_CES
                    ,TO_CHAR(DT.FCALCUL,'YYYY') ANYO_CONTAB
                    ,0 SUMA_ANUL
                    ,fefecto fefecto_Ces
                    ,fvencim fvencim_ces
                    ,NVL(IRESERVA ,0) IREEMBOLSO
                    ,NVL(IRESERVA_MONCON ,0) IREEMBOLSO_MONCON
                    ,NVL(IINTRESFUT ,0) IINTERES
                    ,(select a.sproces from axis.cierres a where a.ctipo = 4 and to_char(a.fperfin, 'YYYYMM') = @periodo)  sproces_rea
                    ,sproces sproces
                    ,( 
                        SELECT max((pintres * cfreres / 12))
                        FROM CUADROCES c
                        WHERE c.scontra = dt.scontra
                        AND c.nversio = dt.nversio
                        AND c.ctramo = dt.ctramo
                        AND c.ccompani = dt.ccompani
                        AND dt.ctramo <> 5
                    ) pintres
                FROM DETREASEGURO dt
            ) R
            ,SEGUROS S
            ,COMPANIAS C
            ,PER_PERSONAS PP
            ,AGE_CORRETAJE AC
            ,PRODUCTOS PR
        WHERE S.SSEGURO   = R.SSEGURO
        AND C.CCOMPANI    = R.CCOMPANI
        AND C.SPERSON     = PP.SPERSON
        AND S.SPRODUC     = PR.SPRODUC
        AND AC.SSEGURO(+) = R.SSEGURO
        AND AC.NMOVIMI(+) = R.NMOV_CORRETAJE
        AND cgenera  <> 2
        and to_char(fcierre, 'YYYYMM') = (
                select to_char(ADD_MONTHS(to_date('@periodo', 'YYYYMM'), -NVL(cfreres,12)), 'YYYYMM')
                FROM CUADROCES c
                WHERE c.scontra = r.scontra
                AND c.nversio   = r.nversio
                AND c.ctramo    = r.ctramo
                AND c.ccompani  = r.ccompani
                AND r.ctramo   <>5
                UNION
                select to_char(ADD_MONTHS(to_date('@periodo', 'YYYYMM'), -NVL(cfreres,12)), 'YYYYMM')
                FROM CUACESFAC c
                WHERE c.sfacult = r.sfacult
                AND r.ctramo    = 5
                AND c.ccompani  = r.ccompani
            )
        and s.sproduc in (select a.sproduc from axis.productos a where a.sproduc not in (6006, 6008) and a.cdivisa = 6)
    )
    SELECT @periodo periodo_contable
        ,compania
        ,ramo_contable
        ,sproduc ramo_prod
        ,unegocio
        ,case when ctramo <> 5 then 'P' else 'F' end tipo_contrato
        ,cod_reasegurador
        ,reasegurador
        ,corredor
        ,scontra contrato
        ,npoliza poliza
        ,ireembolso
        ,ireembolso_moncon
        ,iinteres
        ,iinteres_moncon
        ,iretinteres
        ,iretinteres_moncon
    FROM temp 
    where scontra in (
            select distinct g.scontra
            from axis.agr_contratos g
            join axis.codicontratos c 
                on c.scontra = g.scontra
            join axis.productos a
                on a.cramo = g.cramo
            where a.sproduc not in (6006, 6008)
            and a.cdivisa = 6
            and c.ctiprea = 1
            
            union all
            
            select 0 scontra
            from dual
        )
    AND ctramo <> 5
    """

    sql_sql_t = "DELETE FROM liberty.financiero.revaluo_reaseguro_3_reembolso WHERE periodo_contable = @periodo"

    sql_sql = """
    insert into liberty.financiero.revaluo_reaseguro_3_reembolso (
        periodo_contable
        ,compania
        ,ramo_contable
        ,ramo_prod
        ,unidad_negocios
        ,tipo_contrato
        ,cod_reasegurador
        ,reasegurador
        ,corredor
        ,contrato
        ,poliza
        ,ireembolso
        ,ireembolso_moncon
        ,iinteres
        ,iinteres_moncon
        ,iretinteres
        ,iretinteres_moncon
    )
    VALUES %s
    """

    p_lee_inserta(cnx_ora, cnx_sql, sql_ora.replace('@periodo', str(periodo)), sql_sql.replace('@periodo', str(periodo)), sql_sql_t.replace('@periodo', str(periodo)))

#-----------------------------------------------------------------------------------------------
# 3.3.Consulta 4 Siniestros
#-----------------------------------------------------------------------------------------------
def p_4_siniestros(cnx_ora, cnx_sql, periodo):
    print('\n\n Consulta 4 Siniestros\n')
    sql_ora = """
    SELECT @periodo periodo_contable
        ,DECODE(PAC_CUADRE_ADM.F_ES_VIDA(m.SSEGURO), 1, '02', '01') compania
        ,PAC_ADM.F_CNVPRODGARAN_EXT(m.SPRODUC, dt.CGARANT) RAMO_CONTABLE
        ,m.sproduc ramo_prod
        ,(CASE
            WHEN NVL ( f_parproductos_v (m.SPRODUC, 'PART_LIU'), 0) = 1 AND NVL ( pac_cesionesrea.f_contrato_liu ( dt.SCONTRA), 0) = 1
                THEN '219'
            ELSE SUBSTR (PAC_REDCOMERCIAL.F_BUSCA_PADRE ( 12, NVL (AC.CAGENTE, dt.CAGENTE), NULL, TRUNC (M.FMOVIMI)), -3)
        END) SUCURSAL
        ,dt.tipo_contrato
        ,dt.cod_reasegurador
        ,dt.reasegurador
        ,dt.corredor
        ,dt.scontra contrato
        ,dt.npoliza poliza
        ,dt.nsinies
        ,PAC_CORRETAJE.f_impcor_agente_liu_dec (12, NVL (dt.icesion, 0), AC.CAGENTE,dt.SSEGURO, dt.NMOVIMI, dt.SCONTRA, 6) icesion
        ,PAC_CORRETAJE.f_impcor_agente_liu (12, NVL (dt.icesion_moncon, 0), AC.CAGENTE, dt.SSEGURO, dt.NMOVIMI, dt.SCONTRA)  icesion_moncon
    FROM (
            SELECT d.*
                ,ss.falta faltasin
                ,case when d.ctramo <> 5 then 'P' else 'F' end tipo_contrato
                ,c.ccompani cod_reasegurador
                ,c.tcompani reasegurador
                ,(SELECT ccorred FROM axis.CUADROCES a WHERE a.scontra = d.scontra AND a.nversio = d.nversio AND a.ctramo = d.ctramo AND a.ccompani = d.ccompani) CORREDOR
                ,(
                    SELECT MAX(NMOVIMI)
                    FROM axis.AGE_CORRETAJE
                    WHERE SSEGURO =D.SSEGURO
                    AND NMOVIMI  <=D.NMOVIMI
                ) NMOV_CORRETAJE
            FROM axis.detreaseguro d
            INNER JOIN axis.sin_siniestro ss 
                ON ss.sseguro = d.sseguro 
                AND ss.nsinies = d.nsinies
            join axis.companias c
                on d.ccompani = c.ccompani
            WHERE to_char(d.fcierre, 'YYYYMM') = '@periodo'
            AND d.sproces = (select a.sproces from axis.cierres a where a.ctipo = 4 and to_char(a.fperfin, 'YYYYMM') = @periodo)
            and scontra in (
				select distinct g.scontra
				from axis.agr_contratos g
				join axis.codicontratos c 
					on c.scontra = g.scontra
				join axis.productos a
					on a.cramo = g.cramo
				where a.sproduc not in (6006, 6008)
				and a.cdivisa = 6
				and c.ctiprea = 1
			)	
            AND cgenera = 2
        ) dt
        ,(
            SELECT s.sproduc
                ,m2.FMOVIMI
                ,m2.FEFECTO
                ,m2.NMOVIMI
                ,m2.SSEGURO
                ,m2.FEMISIO
            FROM MOVSEGURO m2
            INNER JOIN seguros s 
                ON s.sseguro = m2.sseguro 
                --AND s.sproduc = 800008
                AND s.sproduc in (select a.sproduc ramo_prod from axis.productos a where a.sproduc not in (6006, 6008) and a.cdivisa = 6)
        ) M
        , AGE_CORRETAJE AC
    WHERE m.sseguro = dt.sseguro
    AND M.NMOVIMI = dt.NMOVIMI
    and ac.sseguro(+) = dt.sseguro
    AND AC.NMOVIMI(+) = dt.NMOV_CORRETAJE
    """
    
    sql_sql_t = "DELETE FROM liberty.financiero.revaluo_reaseguro_4_siniestros WHERE periodo_contable = @periodo"

    sql_sql = """
    insert into liberty.financiero.revaluo_reaseguro_4_siniestros (
        periodo_contable
        ,compania
        ,ramo_contable
        ,ramo_prod
        ,sucursal
        ,tipo_contrato
        ,cod_reasegurador
        ,reasegurador
        ,corredor
        ,contrato
        ,poliza
        ,nsinies
        ,icesion
        ,icesion_moncon
    )
    VALUES %s
    """

    p_lee_inserta(cnx_ora, cnx_sql, sql_ora.replace('@periodo', str(periodo)), sql_sql.replace('@periodo', str(periodo)), sql_sql_t.replace('@periodo', str(periodo)))

#-----------------------------------------------------------------------------------------------
# 9. main: un periodo dinamico, no hay periodos quemados
#-----------------------------------------------------------------------------------------------
def main(solo_periodo=False):
    with closing(conectar()) as cnx_sql:
        # Una transaccion Redshift valida y carga las tres tablas.
        # El contexto hace rollback si cualquiera de las extracciones falla.
        with cnx_sql:
            periodo = obtener_periodo(cnx_sql)
            print("Periodo contable obtenido de staging:", periodo, flush=True)

            if solo_periodo:
                print("Modo solo lectura: no se ejecutaron DELETE ni INSERT.", flush=True)
                return

            with closing(p_conexion_ora()) as cnx_ora:
                p_1_proporcional_facultativo(cnx_ora, cnx_sql, periodo)
                p_3_reembolso(cnx_ora, cnx_sql, periodo)
                p_4_siniestros(cnx_ora, cnx_sql, periodo)

        print(f"IPA-15: cargue tecnico confirmado para el periodo {periodo}.", flush=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description="IPA-15 - Extraccion tecnica IAXIS a Redshift")
    parser.add_argument("--solo-periodo", action="store_true",
                        help="Consultar el periodo de staging sin cargar tablas.")
    args = parser.parse_args()
    main(solo_periodo=args.solo_periodo)
