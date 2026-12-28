import cx_Oracle
import pyodbc
import os
import json

#-----------------------------------------------------------------------------------------------
# 1.Conexión a las bases de datos
#-----------------------------------------------------------------------------------------------
def p_conexion():
    path = os.environ['USERPROFILE']
    f = open(path + "\.python\config.json")

    # returns JSON object as a dictionary
    data = json.load(f)

    #Get Sharepoint conexion data
    username = data["cnx bd ora iaxis"]["user"]
    password = data["cnx bd ora iaxis"]["pwd"]
    dsn = data["cnx bd ora iaxis"]["dsn"]
    port = 5961
    encoding = 'UTF-8'

    cnx_ora = None

    try:
        cnx_ora = cx_Oracle.connect(username, password, dsn, encoding=encoding)
        # show the version of the Oracle Database
        #print(cnx_ora.version)
       
    except cx_Oracle.Error as error:
        print(error)

    cnx_sql = pyodbc.connect('DRIVER={SQL Server};SERVER=wdbanal-dwhp01;DATABASE=liberty;TRUSTED_CONNECTION=1', autocommit=True)

    return cnx_ora, cnx_sql

#----------------------------------------------------------------------
# 2.Ejecutar las queries de lectura e insercion
#----------------------------------------------------------------------
def p_lee_inserta(cnx_ora, cnx_sql, sql_ora, sql_sql, sql_sql_t):
    cursor_sql = cnx_sql.cursor()
    cursor_sql.execute(sql_sql_t)
    cursor_sql = cnx_sql.cursor()

    cursor_ora = cnx_ora.cursor()
    cursor_ora.execute("alter session set current_schema = AXIS")
    cursor_ora.execute(sql_ora)
    i = 0
    while True:
        row = cursor_ora.fetchone()
        if row is None:
            break
        #print(row)
        cursor_sql.execute(sql_sql, row)
        i = i + 1
        if i % 10 == 0:
            if i % 100 == 0:
                print("!", end='', flush=True)
            else:
                print(".", end='', flush=True)
            if i % 1000 == 0:
                print("")

    
#-----------------------------------------------------------------------------------------------
# 3.1.Consulta 1 Proporcional
#-----------------------------------------------------------------------------------------------
def p_1_proporcional_facultativo(cnx_ora, cnx_sql, periodo):
    print('\n\n Consulta 1 Proporcional \n')
    sql_ora = """
    --select * from (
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
            --select *
            FROM axis.detreaseguro d 
            join axis.companias c
                on d.ccompani = c.ccompani
            --WHERE fcierre = TO_DATE('31/03/2026','DD/MM/YYYY')
            WHERE to_char(d.fcierre, 'YYYYMM') = '@periodo'
            AND d.sproces = (select a.sproces from axis.cierres a where a.ctipo = 4 and to_char(a.fperfin, 'YYYYMM') = @periodo)
            AND d.scontra = 800087 --sale de axis.agr_contratos/axis.v_productos, pendiente por automatizar
            --AND ctramo <> 5 --Este es proporcional, con = 5 seria facultativo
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
                AND s.sproduc = 800008
        ) M
        ,axis.AGE_CORRETAJE AC
    WHERE m.sseguro = dt.sseguro
    AND M.NMOVIMI = dt.NMOVIMI
    and ac.sseguro(+) = dt.sseguro
    AND AC.NMOVIMI(+) = dt.NMOV_CORRETAJE
    --)
    --where coalesce(icesion, 0) + coalesce(icomisi, 0) + coalesce(ireserva, 0) + coalesce(iretefu, 0) <> 0
    """

    sql_sql_t = "delete a from liberty.financiero.revaluo_reaseguro_1_proporcional_facultativo a where a.periodo_contable = @periodo"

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
    VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)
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
            ,R.FCONTAB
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
                    --,(SELECT fcierre FROM cierres WHERE ctipo = 4 AND fperfin = :wFECHA) FCONTAB
                    ,(SELECT fcierre FROM cierres WHERE ctipo = 4 and to_char(fperfin, 'YYYY/MM/DD') = '2026/03/31') FCONTAB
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
                    ,NVL(IINTRESFUT ,0) IINTERES --,
                    --,:wsproces sproces
                    ,(select a.sproces from axis.cierres a where a.ctipo = 4 and to_char(a.fperfin, 'YYYYMM') = @periodo)  sproces_rea
                    ,sproces sproces
                    ,( 
                        SELECT max((pintres * cfreres / 12))
                        FROM CUADROCES c
                        WHERE c.scontra = dt.scontra
                        AND c.nversio = dt.nversio
                        AND c.ctramo = dt.ctramo
                        AND c.ccompani = dt.ccompani
                        AND dt.ctramo <>5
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
                --SELECT ADD_MONTHS(:wFECHA, -NVL(cfreres,12))
                --SELECT ADD_MONTHS(to_date('2026/03/31', 'YYYY/MM/DD'), -NVL(cfreres,12))
                select to_char(ADD_MONTHS(to_date('@periodo', 'YYYYMM'), -NVL(cfreres,12)), 'YYYYMM')
                FROM CUADROCES c
                WHERE c.scontra = r.scontra
                AND c.nversio   = r.nversio
                AND c.ctramo    = r.ctramo
                AND c.ccompani  = r.ccompani
                AND r.ctramo   <>5
                UNION
                --SELECT ADD_MONTHS(:wFECHA, -NVL(cfreres,12))
                --SELECT ADD_MONTHS(to_date('2026/03/31', 'YYYY/MM/DD'), -NVL(cfreres,12))
                select to_char(ADD_MONTHS(to_date('@periodo', 'YYYYMM'), -NVL(cfreres,12)), 'YYYYMM')
                FROM CUACESFAC c
                WHERE c.sfacult = r.sfacult
                AND r.ctramo    = 5
                AND c.ccompani  = r.ccompani
            )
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
    WHERE scontra = 800087 
    AND ctramo <> 5
    """

    sql_sql_t = "delete a from liberty.financiero.revaluo_reaseguro_3_reembolso a where a.periodo_contable = @periodo"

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
    VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)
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
            --WHERE fcierre = TO_DATE('31/03/2026','DD/MM/YYYY')
            --AND sproces = 207689548 --***************************************************
            WHERE to_char(d.fcierre, 'YYYYMM') = '@periodo'
            AND d.sproces = (select a.sproces from axis.cierres a where a.ctipo = 4 and to_char(a.fperfin, 'YYYYMM') = @periodo)
            AND scontra = 800087
            --AND ctramo <> 5
            AND cgenera=2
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
                AND s.sproduc=800008
        ) M
        , AGE_CORRETAJE AC
    WHERE m.sseguro = dt.sseguro
    AND M.NMOVIMI = dt.NMOVIMI
    and ac.sseguro(+) = dt.sseguro
    AND AC.NMOVIMI(+) = dt.NMOV_CORRETAJE
    """
    
    sql_sql_t = "delete a from liberty.financiero.revaluo_reaseguro_4_siniestros a where a.periodo_contable = @periodo"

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
    VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?)
    """

    p_lee_inserta(cnx_ora, cnx_sql, sql_ora.replace('@periodo', str(periodo)), sql_sql.replace('@periodo', str(periodo)), sql_sql_t.replace('@periodo', str(periodo)))

#-----------------------------------------------------------------------------------------------
# 9.main
#-----------------------------------------------------------------------------------------------
def main(periodo):
    print("Se va a cargar el periodo:", periodo)
    cnx_ora, cnx_sql = p_conexion()
    
    p_1_proporcional_facultativo(cnx_ora, cnx_sql, periodo)
    print()
    
    p_3_reembolso(cnx_ora, cnx_sql, periodo)
    print()
    
    p_4_siniestros(cnx_ora, cnx_sql, periodo)
    print()
    
    cnx_ora.close()
    cnx_sql.close()
   

#----------------------------------------------------------------------
# 
#----------------------------------------------------------------------
periodo = 202604
#main(202512)
#main(202601)
#main(202602)
main(202603)
main(periodo)

