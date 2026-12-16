#------------------------------------------------
# Proyecto IPA
# Generar archivos de Validacion y publicarlos en Sharepoint
#
# 2025/03/19 HDI MAC
#   Version inicial
#------------------------------------------------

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
from columnas_valida import COLUMNAS

CARPETA = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'archivos')
os.makedirs(CARPETA, exist_ok=True)

# Solo con el segundo argumento "publicar" se sube a Sharepoint y se avisa por correo.
# Sin el, solo se generan los archivos (pruebas).
PUBLICAR = len(sys.argv) > 2 and sys.argv[2].lower() == 'publicar'


def genera_csv(fuente):
    #------------------------------------------------
    # Definir el sql desde un archivo
    #------------------------------------------------
    columnas = COLUMNAS[fuente]
    sql = "select " + ", ".join(columnas) + " from liberty.ipa.dwh_" + fuente + "_valida"
    if fuente.lower() == "sobrecomisiones":
        sql = sql.replace("liberty.ipa.", "liberty.ipa_pruebas.")
    
    #------------------------------------------------
    # Generar el archivo CSV
    #------------------------------------------------    
    c_i = 100 # Tamaño del bloque
    c_h = 0

    file = os.path.join(CARPETA, 'dwh_' + fuente + '_valida.csv')

    for c in pd.read_sql(sql, con=CNX, chunksize=c_i):
        print (".", end="", flush=True)
        c.columns = columnas
        if c_h == 0:
            c.to_csv(file, index=False, header=True, mode='w')
            c_h = 1
        else:
            c.to_csv(file, index=False, header=False, mode='a')
    
    print()

    #------------------------------------------------
    # Subir a Sharepoint
    #------------------------------------------------        
    if not PUBLICAR:
        print('Sin publicar: ' + file)
        return
    p_sharepoint(file, '/Financiero/IPA/valida')
    
    #------------------------------------------------
    # Fin
    #------------------------------------------------

#------------------------------------------------
# Se recibe el argumento de que interfaz procesar
#------------------------------------------------
#G:\MAC\WPy64-3850\python-3.8.5.amd64\python.exe -i "G:\Archivos\_Python\financiero\IPA_genera_interfaz.py" pro_rec_com_sin_gen
if sys.argv[1] == 'pro_rec_com_sin_gen':
    print('genera_pro_rec_com_sin_gen()')
    genera_csv('produccion')
    genera_csv('recaudo')
    genera_csv('comisiones')
    genera_csv('siniestros')
    genera_csv('generica')

#06
if sys.argv[1] == 'sobrecomisiones':
    genera_csv('sobrecomisiones')

#07
if sys.argv[1] == 'reaseguros':
    genera_csv('reaseguros')

#08
if sys.argv[1] == 'reserva':
    genera_csv('reserva')

#09
if sys.argv[1] == 'provision_cartera':
    genera_csv('provisioncart')

#10
if sys.argv[1] == 'payroll':
    genera_csv('payroll')

#11
if sys.argv[1] == 'gastos_bancarios':
    genera_csv('gastos_bancarios')

CNX.close()
