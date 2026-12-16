#------------------------------------------------
# Proyecto IPA
# Generar archivos de Interfaz y publicarlos en Sharepoint
#
# 2025/03/19 HDI MAC
#   Version inicial
# 2025/05/16 HDI MAC
#   AITSSD-3057 Cambio de nombre COLGenerica a COLSobrecomisiones - SAP -IPA
#------------------------------------------------
#import pyodbc
#import pandas as pd
#import csv
#import os
import sys
from datetime import datetime
import time
import to_email
from to_csv_zip_shp import *

CARPETA = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'archivos')
os.makedirs(CARPETA, exist_ok=True)

# Solo con el segundo argumento "publicar" se sube a Sharepoint y se avisa por correo.
# Sin el, solo se generan los archivos (pruebas).
PUBLICAR = len(sys.argv) > 2 and sys.argv[2].lower() == 'publicar'


def genera_csv(fuente, periodo, extractid):
    #------------------------------------------------
    # Definir el sql desde un archivo
    #------------------------------------------------
    sql_select = """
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
	,SAPSequence SAPAssignmentNumber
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
    """
    
    sql_adic = ""

    if fuente == 'Gastos_Bancarios':
        sql_adic = """
	,SAPRefKey3
	,SAPRefKey2
	,'' BlankValue    
        """
    if fuente == 'Reaseguros' or fuente == 'Investment':
        sql_adic = """
	,SAPRefKey3
	,SAPRefKey2
        """
        
    if fuente == 'Comisiones' or fuente == 'ProvisionCart' or fuente == 'Payroll':
        sql_adic = """
	,'' SAPRefKey3
	,'' SAPRefKey2
        """

    if fuente == 'Revaluo_Siniestros' or fuente == 'RevaluoProvisionCart' or fuente == 'RevaluoReaseguros' or fuente == 'Revaluo_Reaseguro_Siniestros':
        sql_adic = """
    ,SAPRefKey3
    ,'' SAPRefKey2
    ,SAPRefKey1
        """

    if fuente == 'Revaluo_Cartera':
        sql_adic = """
    ,SAPRefKey3
    ,SAPRefKey2
    ,SAPRefKey1
        """
        
    sql_from = """
from liberty.ipa.dwh_@fuente_h 
where periodo_contable = @p_periodo
and extractid in ('@p_extractid')
order by cast(SAPSequence as int) 
    """
    
    # Nombres del encabezado tal como se escriben arriba (Redshift los devuelve en minuscula)
    encabezado = [x.split()[-1] for x in (sql_select + sql_adic).replace('select', '', 1).split(',')]

    if fuente.lower() == 'sobrecomisiones':
        sql_from = sql_from.replace('liberty.ipa.', 'liberty.ipa_pruebas.')

    sql = sql_select + sql_adic + sql_from
    #print (sql)

    #------------------------------------------------
    # Generar el archivo CSV
    #------------------------------------------------    
    c_i = 100 # Tamaño del bloque
    c_h = 0

    sql = sql.replace('@fuente', fuente).replace('@p_periodo', str(periodo)).replace('@p_extractid', extractid)
    #print(sql)
    #if fuente == 'SobreComisiones':
    #    fuente = 'Generica'
    
    prefijo = 'CO' if fuente == 'Payroll' else 'COL'
    file = os.path.join(CARPETA, prefijo + fuente.replace('_', '') + extractid + '.csv')

    print(file)
    for c in pd.read_sql(sql, con=CNX, chunksize=c_i):
        print (".", end="", flush=True)
        c.columns = encabezado
        if c_h == 0:
            c.to_csv(file, index=False, header=True, mode='w')
            c_h = 1
        else:
            c.to_csv(file, index=False, header=False, mode='a')

    #Quitar ultimo enter del archivo
    with open(file, 'r', encoding='utf-8') as f:
        c1 = f.read()[:-1]
    with open(file, 'w', encoding='utf-8') as f:
        f.write(c1)

    print('ok')

    if not PUBLICAR:
        print('Sin publicar: ' + file)
        return

    #------------------------------------------------
    # Subir a Sharepoint
    #------------------------------------------------        
    p_sharepoint(file, '/Financiero/IPA/' + str(periodo))
    
    #----------------------------------------------------------------
    #print('4.Envio correo de exito')
    #----------------------------------------------------------------
    emails ='marioa.caycedo@hdiseguros.com.co;pablo.demoya;nestor.rojas@hdiseguros.com.co'
    subject = 'Hola<br><br>Se publicaron los archivos de interfaz en <a href=https://hdiseguroscom.sharepoint.com/:f:/r/teams/SiniestrosBPMSIRDWHySoporteiaxis-DWH/Shared%20Documents/DWH/_Compartida/Financiero/IPA?csf=1&web=1&e=trSPs2>Sharepoint</a><br><br>Saludos'
    to_email.envia_email_html(emails, 'IPA - Se subio el archivo(s) de la fuente ' + fuente + ' periodo ' + str(periodo) + ' y extractID ' + extractid, subject)

    #------------------------------------------------
    # Fin
    #------------------------------------------------

def p01_genera_pro_rec_com_sin_gen():
    #------------------------------------------------
    # Generar los archivos de las interfases de Produccion, Recaudo, Comisiones, Siniestros, Generica, Generica, SobreComisiones
    #------------------------------------------------
    sql = """
select a.origen
	,a.periodo_contable
	,e.extractid
from liberty.ipa.secuencia_extract_id e
join (
		select distinct
			interfaz
			,lower(replace(interfaz, 'COL', '')) origen
			,coalesce(b.mdfcg || '_' || right('0' || b.mdhcg, 6), cast(b.mdpek as varchar)) fecha_cargue_fuente
			,b.mdpek periodo_contable
		from stg_liberty.middleware.base b
		join liberty.ipa.homologa_mdss d
			on b.mdss = d.mdss
	) a
	on  e.interfaz = a.interfaz
	and e.fecha_cargue_fuente = a.fecha_cargue_fuente
"""

    cursor = CNX.cursor()
    cursor.execute(sql)
    rows = cursor.fetchall()
    for row in rows:
        print(row[0], row[1], row[2])
        genera_csv(row[0], row[1], row[2])

def p06_genera_sobrecomisiones():
    #------------------------------------------------
    # Generar los archivos de las interfases de Reaseguros
    #------------------------------------------------
    sql = """
select 'Sobrecomisiones' origen
    ,b.periodo_contable
	,e.extractid
from (
		select distinct
			cast(b.periodo_contable as int) periodo_contable
		from liberty.middleware_pruebas.dwh_sobrecomisiones_dia b
	) b
join liberty.ipa_pruebas.secuencia_extract_id e
	on b.periodo_contable = e.periodo_contable
	and e.interfaz = 'COLSOBRECOMISIONES'
"""

    cursor = CNX.cursor()
    cursor.execute(sql)
    rows = cursor.fetchall()
    for row in rows:
        print(row[0], row[1], row[2])
        genera_csv(row[0], row[1], row[2])

def p07_genera_reaseguros():
    #------------------------------------------------
    # Generar los archivos de las interfases de Reaseguros
    #------------------------------------------------
    sql = """
select 'Reaseguros' origen
    ,b.periodo_contable
	,e.extractid
from (
		select max(mdpek) periodo_contable
		from liberty.middleware.base_reaseguros_h

	) b
join liberty.ipa.secuencia_extract_id e
	on b.periodo_contable = e.periodo_contable
	and e.interfaz = 'COLREASEGUROS'
"""

    cursor = CNX.cursor()
    cursor.execute(sql)
    rows = cursor.fetchall()
    for row in rows:
        print(row[0], row[1], row[2])
        genera_csv(row[0], row[1], row[2])

def p08_genera_reserva():
    #------------------------------------------------
    # Generar los archivos de las interfases de Reaseguros
    #------------------------------------------------
    sql = """
select 'Reserva' origen
    ,b.periodo_contable
	,e.extractid
from (
		select distinct
			cast(b.periodo_contable as int) periodo_contable
		from liberty.middleware.dwh_reserva_dia b
	) b
join liberty.ipa.secuencia_extract_id e
	on b.periodo_contable = e.periodo_contable
	and e.interfaz = 'COLRESERVA'
"""

    cursor = CNX.cursor()
    cursor.execute(sql)
    rows = cursor.fetchall()
    for row in rows:
        print(row[0], row[1], row[2])
        genera_csv(row[0], row[1], row[2])


def p09_genera_provision_cartera():
    #------------------------------------------------
    # Generar los archivos de las interfases de Provison Cartera
    #------------------------------------------------
    sql = """
select 'ProvisionCart' origen
    ,b.periodo_contable
	,e.extractid
from (
		select distinct
			cast(b.periodo_contable as int) periodo_contable
		from liberty.middleware.dwh_provision_dia b
	) b
join liberty.ipa.secuencia_extract_id e
	on b.periodo_contable = e.periodo_contable
	and e.interfaz = 'COLPROVISIONCART'
"""

    cursor = CNX.cursor()
    cursor.execute(sql)
    rows = cursor.fetchall()
    for row in rows:
        print(row[0], row[1], row[2])
        genera_csv(row[0], row[1], row[2])

def p10_genera_payroll():
    #------------------------------------------------
    # Generar los archivos de las interfases de Provison Cartera
    #------------------------------------------------
    sql = """
select 'Payroll' origen
    ,b.periodo_contable
	,e.extractid
from (
		select max(c.mdpek) periodo_contable
		from liberty.middleware.base_payroll_h c 
		where c.mdss not like 'COPay%'
	) b
join liberty.ipa.secuencia_extract_id e
	on b.periodo_contable = e.periodo_contable
	and e.interfaz = 'COPAYROLL'
"""

    cursor = CNX.cursor()
    cursor.execute(sql)
    rows = cursor.fetchall()
    for row in rows:
        print(row[0], row[1], row[2])
        genera_csv(row[0], row[1], row[2])
    
def p11_genera_gastos_bancarios():
    #------------------------------------------------
    # Generar los archivos de las interfases de Provison Cartera
    #------------------------------------------------
    sql = """
select 'Gastos_Bancarios' origen
    ,b.periodo_contable
	,e.extractid
	,e.fecha_cargue_fuente
from (
		select left(replace(b.nombre_archivo, 'COLGTOSBANCARIOS', ''), 8) || ' ' || right(left(replace(b.nombre_archivo, 'COLGTOSBANCARIOS', ''), 14), 6) fecha_cargue_fuente
			,cast(to_char(dateadd(day, -10, to_date(left(replace(b.nombre_archivo, 'COLGTOSBANCARIOS', ''), 8), 'YYYYMMDD')), 'YYYYMM') as int) periodo_contable
		from (
				select distinct c.nombre_archivo
				from liberty.middleware.base_gastos_bancarios_h c
				where datediff(second, fecha_cargue, cast(convert_timezone('America/Bogota', getdate()) as timestamp))  < 11300
			) b
	) b
join liberty.ipa.secuencia_extract_id e
	on b.periodo_contable = e.periodo_contable
	and b.fecha_cargue_fuente = e.fecha_cargue_fuente
	and e.interfaz = 'COLGASTOSBANCARIOS'
"""

    cursor = CNX.cursor()
    cursor.execute(sql)
    rows = cursor.fetchall()
    for row in rows:
        print(row[0], row[1], row[2])
        genera_csv(row[0], row[1], row[2])

def p12_genera_investment():
    #------------------------------------------------
    # Generar los archivos de las interfases de Investment
    #------------------------------------------------
    sql = """
select 'Investment' origen
    ,b.periodo_contable
	,e.extractid
	,e.fecha_cargue_fuente
from (
		select distinct 
			left(replace(nombre_archivo, 'COLINVESTMENT', ''), 8) || '_' || right(left(replace(nombre_archivo, 'COLINVESTMENT', ''), 14), 6) fecha_cargue_fuente
			,cast(to_char(dateadd(day, -3, to_date(left(replace(nombre_archivo, 'COLINVESTMENT', ''), 8), 'YYYYMMDD')), 'YYYYMM') as int) periodo_contable
		from liberty.middleware.base_investment_h 
		where datediff(day, fecha_cargue, cast(convert_timezone('America/Bogota', getdate()) as timestamp)) <= 0
	) b
left join liberty.ipa.secuencia_extract_id e
	on b.periodo_contable = e.periodo_contable
	and b.fecha_cargue_fuente = e.fecha_cargue_fuente
	and e.interfaz = 'COLINVESTMENT'
    """

    cursor = CNX.cursor()
    cursor.execute(sql)
    rows = cursor.fetchall()
    for row in rows:
        print(row[0], row[1], row[2])
        genera_csv(row[0], row[1], row[2])

def p13_genera_revaluo_cartera():
    #------------------------------------------------
    # Generar los archivos de las interfases de Reaseguros
    #------------------------------------------------
    sql = """
select 'Revaluo_Cartera' origen
    ,b.periodo_contable
	,e.extractid
from (
		select max(periodo_contable) periodo_contable
		from liberty.financiero.cartera_deltas
	) b
join liberty.ipa.secuencia_extract_id e
	on b.periodo_contable = e.periodo_contable
	and e.interfaz = 'COLREVALUOCARTERA'
"""

    cursor = CNX.cursor()
    cursor.execute(sql)
    rows = cursor.fetchall()
    for row in rows:
        print(row[0], row[1], row[2])
        genera_csv(row[0], row[1], row[2])

def p14_genera_revaluo_provision_cartera():
    #------------------------------------------------
    # Generar los archivos de las interfases de Reaseguros
    #------------------------------------------------
    sql = """
select 'RevaluoProvisionCart' origen
    ,b.periodo_contable
	,e.extractid
from (
		select max(periodo_contable) periodo_contable
		from liberty.financiero.cartera_deltas
	) b
join liberty.ipa.secuencia_extract_id e
	on b.periodo_contable = e.periodo_contable
	and e.interfaz = 'COLREVALUOPROVISIONCART'
"""

    cursor = CNX.cursor()
    cursor.execute(sql)
    rows = cursor.fetchall()
    for row in rows:
        print(row[0], row[1], row[2])
        genera_csv(row[0], row[1], row[2])

def p15_genera_revaluo_reaseguros():
    #------------------------------------------------
    # Generar los archivos de las interfases de Reaseguros
    #------------------------------------------------
    sql = """
select 'RevaluoReaseguros' origen
    ,b.periodo_contable
	,e.extractid
from (
		select max(mdpek) periodo_contable
		from liberty.middleware.base_revaluo_reaseguros_h
	) b
join liberty.ipa.secuencia_extract_id e
	on b.periodo_contable = e.periodo_contable
	and e.interfaz = 'COLREVALUOREASEGUROS'
"""

    cursor = CNX.cursor()
    cursor.execute(sql)
    rows = cursor.fetchall()
    for row in rows:
        print(row[0], row[1], row[2])
        genera_csv(row[0], row[1], row[2])

def p16_genera_revaluo_siniestros():
    #------------------------------------------------
    # Generar los archivos de las interfases de Reaseguros
    #------------------------------------------------
    sql = """
select 'Revaluo_Siniestros' origen
    ,b.periodo_contable
	,e.extractid
from (
		select max(periodo_contable) periodo_contable
		from liberty.financiero.revaluo_reaseguros
	) b
join liberty.ipa.secuencia_extract_id e
	on b.periodo_contable = e.periodo_contable
	and e.interfaz = 'COLRevaluoSiniestros'
"""

    cursor = CNX.cursor()
    cursor.execute(sql)
    rows = cursor.fetchall()
    for row in rows:
        print(row[0], row[1], row[2])
        genera_csv(row[0], row[1], row[2])

def p17_genera_revaluo_reaseguros_siniestros():
    #------------------------------------------------
    # Generar los archivos de las interfases de Reaseguros
    #------------------------------------------------
    sql = """
select 'Revaluo_Reaseguro_Siniestros' origen
    ,b.periodo_contable
	,e.extractid
from (
        select max(periodo_contable) periodo_contable
        from stg_liberty.sini.stg_sin_revaluo_reaseguro_contable 
	) b
join liberty.ipa.secuencia_extract_id e
	on b.periodo_contable = e.periodo_contable
	and e.interfaz = 'COLREVALUOREASINIESTROS'
"""

    cursor = CNX.cursor()
    cursor.execute(sql)
    rows = cursor.fetchall()
    for row in rows:
        print(row[0], row[1], row[2])
        genera_csv(row[0], row[1], row[2])

#------------------------------------------------
# Se recibe el argumento de que interfaz procesar
#------------------------------------------------
#G:\MAC\WPy64-3850\python-3.8.5.amd64\python.exe -i "G:\Archivos\_Python\financiero\IPA_genera_interfaz.py" pro_rec_com_sin_gen
if sys.argv[1] == 'pro_rec_com_sin_gen':
    print('p01_genera_pro_rec_com_sin_gen()')
    p01_genera_pro_rec_com_sin_gen()

if sys.argv[1] == 'sobrecomisiones':
    print('p06_genera_sobrecomisiones()')
    p06_genera_sobrecomisiones()

if sys.argv[1] == 'reaseguros':
    print('p07_genera_reaseguros()')
    p07_genera_reaseguros()

if sys.argv[1] == 'reserva':
    print('p08_genera_reserva()')
    p08_genera_reserva()

if sys.argv[1] == 'provision_cartera':
    print('p09_genera_provision_cartera()')
    p09_genera_provision_cartera()

if sys.argv[1] == 'payroll':
    print('p10_genera_payroll()')
    p10_genera_payroll()

if sys.argv[1] == 'gastos_bancarios':
    print('p11_genera_gastos_bancarios()')
    p11_genera_gastos_bancarios()

if sys.argv[1] == 'Investment':
    print('p12_genera_investment()')
    p12_genera_investment()

if sys.argv[1] == 'revaluo_cartera':
    print('p13_genera_revaluo_cartera()')
    p13_genera_revaluo_cartera()

if sys.argv[1] == 'revaluoprovisioncart':
    print('p14_genera_revaluo_provision_cartera()')
    p14_genera_revaluo_provision_cartera()

if sys.argv[1] == 'revaluoreaseguros':
    print('p15_genera_revaluo_reaseguros()')
    p15_genera_revaluo_reaseguros()

if sys.argv[1] == 'revaluosiniestros':
    print('p16_genera_revaluo_siniestros()')
    p16_genera_revaluo_siniestros()

if sys.argv[1] == 'revaluoreasegurossiniestros':
    print('p17_genera_revaluo_reaseguros_siniestros()')
    p17_genera_revaluo_reaseguros_siniestros()

CNX.close()
