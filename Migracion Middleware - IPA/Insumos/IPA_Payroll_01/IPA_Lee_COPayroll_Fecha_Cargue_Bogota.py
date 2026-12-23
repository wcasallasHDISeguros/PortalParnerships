import os

import boto3
import psycopg2
import codecs

session = boto3.Session(profile_name="hdi_analitica_prod")
credentials = session.get_credentials().get_frozen_credentials()

# --- Configuración: variables de entorno, sin credenciales en el código ---
RS_HOST = 'corshftanltc-dprogramp.hdicolombia.com.co'
RS_PORT = 9519
RS_DB = 'liberty'
RS_USER = 'liberty_wh_user'
RS_PASSWORD = 'Liberty@321user'

S3_BUCKET = 'hdi-deploy-730335252934'
S3_PREFIX = 'IPA'
AWS_ACCESS_KEY_ID = credentials.access_key
AWS_SECRET_ACCESS_KEY = credentials.secret_key

# [VERIFICAR] Redshift no admite referencias cruzadas entre bases de datos (database.schema.table).
# Ajustar a esquema.tabla de la base conectada o a la estrategia de bases/esquemas definida.
TABLA_STG = 'stg_liberty.middleware.base_payroll'
TABLA_H = 'liberty.middleware.base_payroll_h'

# Carpeta donde se leen los archivos
CARPETA = r"D:\Archivos\_Python\financiero\Middleware\IPA copayroll y gastos bancarios"

ENCODING_ORIGEN = 'latin-1'

def conectar():
    cnx = psycopg2.connect(
        host=RS_HOST,
        port=RS_PORT,
        dbname=RS_DB,
        user=RS_USER,
        password=RS_PASSWORD,
        sslmode='require',
    )
    cnx.autocommit = True  # igual que autocommit=True del original
    return cnx

def _ansi_fallback(err):
    # Bytes sin carácter asignado en cp1252 (p. ej. 0x8D): se usa el equivalente latin-1 y se reporta
    b = err.object[err.start:err.end]
    print(f"[VERIFICAR] byte no definido en ANSI {b.hex().upper()} en posición {err.start}")
    return (b.decode('latin-1'), err.end)

codecs.register_error('ansi_fallback', _ansi_fallback)


def convertir_a_utf8(file):
    # Redshift COPY solo acepta UTF-8. Origen ANSI (cp1252); copia temporal, el original no se modifica.
    with open(file, 'r', encoding='cp1252', errors='ansi_fallback', newline='') as f:
        contenido = f.read()
    temp = file + '.utf8.tmp'
    with open(temp, 'w', encoding='utf-8', newline='') as f:
        f.write(contenido)
    return temp

def quitar_ultimo_registro(file):
    # Excluye el último registro del archivo (no debe cargarse).
    # Lee en ANSI (cp1252) y escribe en UTF-8 para COPY; devuelve una copia temporal. El original no se modifica.
    with open(file, 'r', encoding='cp1252', errors='ansi_fallback', newline='') as f:
        lineas = f.read().splitlines(keepends=True)
    while lineas and lineas[-1].strip() == '':
        lineas.pop()
    if lineas:
        lineas.pop()  # [VERIFICAR] registro final a excluir
    temp = file + '.sin_ultimo.tmp'
    with open(temp, 'w', encoding='utf-8', newline='') as f:
        f.writelines(lineas)
    return temp
    
def cargar_a_s3(file, nombre):
    # Reemplazo de bcp: el archivo se sube a S3 para luego usar COPY.
    key = f"{S3_PREFIX}/{nombre}"
    boto3.client('s3').upload_file(file, S3_BUCKET, key)
    return f"s3://{S3_BUCKET}/{key}"

def f_carga_file(file):
    cnx_rs = conectar()
    cursor_rs = cnx_rs.cursor()
    try:
        # Truncar staging
        cursor_rs.execute(f"TRUNCATE TABLE {TABLA_STG}")        
        temp = convertir_a_utf8(file)        
        temp2 = quitar_ultimo_registro(temp)
        try:
            s3_uri = cargar_a_s3(temp2, os.path.basename(file))
        finally:
            os.remove(temp)
            os.remove(temp2)
       
        print(file, s3_uri)
        copy_sql = f"""
        COPY {TABLA_STG}
        FROM '{s3_uri}'
        ACCESS_KEY_ID '{AWS_ACCESS_KEY_ID}'
        SECRET_ACCESS_KEY '{AWS_SECRET_ACCESS_KEY}'
        DELIMITER ';'
        IGNOREHEADER 1
        """
         
        cursor_rs.execute(copy_sql)           
       
        # Cargue a la tabla histórica
        cursor_rs.execute(f"DELETE FROM {TABLA_H} WHERE nombre_archivo = %s", (os.path.basename(file),))
        cursor_rs.execute(
            f"""
            INSERT INTO {TABLA_H} (
                MDSS, MDINT, MDPEK, MDCNT, MDCO, MDRC, MDSUL, MDMCU, MDDCT, CUIF, CODIGO_SAP,
                CONCEPTO_SAP, MDNAT, MDMTR, MDTXP, MDTXN, MDDV, MDCRCD, MDAAG, MDFGN, MDHGN,
                MDPID, MDUSU, MDFCG, MDHCG, TEXTO,
                NOMBRE_ARCHIVO, FECHA_CARGUE
            )
            SELECT MDSS, MDINT, MDPEK, MDCNT, MDCO, MDRC, MDSUL, MDMCU, MDDCT, CUIF, CODIGO_SAP,
                CONCEPTO_SAP, MDNAT, MDMTR, MDTXP, MDTXN, MDDV, MDCRCD, MDAAG, MDFGN, MDHGN,
                MDPID, MDUSU, MDFCG, MDHCG, TEXTO,
                %s, CONVERT_TIMEZONE(CURRENT_SETTING('timezone'), 'America/Bogota', GETDATE())
            FROM {TABLA_STG}
            """,
            (os.path.basename(file),),
        )
        cursor_rs.execute(f"DELETE FROM {TABLA_H} WHERE mdss = %s", ('COPayroll',))
    finally:
        cursor_rs.close()
        cnx_rs.close()

def main():
    # traer listado de archivos en la carpeta configurada
    print(os.listdir(CARPETA))
    #renombrar_archivos(CARPETA)
    files = [
        os.path.join(CARPETA, f) for f in os.listdir(CARPETA)
        if (f[:9] == 'COPayroll') and f[-4:] == '.csv'
    ]
    
    for file in files:
        print(file) 
        f_carga_file(file)

main()
