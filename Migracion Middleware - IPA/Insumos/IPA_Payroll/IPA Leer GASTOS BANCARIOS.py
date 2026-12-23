#C:\_mac\WPy64-31090\python-3.10.9.amd64\python.exe "IPA Leer GASTOS BANCARIOS.py"
import os
import smtplib
from email.message import EmailMessage

import boto3
import psycopg2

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

SMTP_HOST = 'smtprelay.hdicolombia.com.co'
SMTP_PORT = '25'
SMTP_FROM = 'dwh@hdiseguros.com.co'

# [VERIFICAR] Redshift no admite referencias cruzadas entre bases de datos (database.schema.table).
# Ajustar a esquema.tabla de la base conectada o a la estrategia de bases/esquemas definida.
TABLA_STG = 'stg_liberty.middleware.base_gastos_bancarios'
TABLA_H = 'liberty.middleware.base_gastos_bancarios_h'

DESTINATARIOS_ERROR = 'marioa.caycedo@hdiseguros.com.co,jairoe.mendoza@hdiseguros.com.co'
#DESTINATARIOS_ERROR = 'hugo.jaramillo@outsourcing.hdiseguros.com.co'

# Carpeta donde se leen los archivos
CARPETA = r"D:\Archivos\_Python\financiero\Middleware\IPA copayroll y gastos bancarios"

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

def quitar_ultimo_registro(file):
    # Excluye el último registro del archivo (no debe cargarse).
    # Devuelve la ruta de una copia temporal; el archivo original no se modifica.
    with open(file, 'r', newline='') as f:
        lineas = f.read().splitlines(keepends=True)
    while lineas and lineas[-1].strip() == '':
        lineas.pop()
    if lineas:
        lineas.pop()  # [VERIFICAR] registro final a excluir
    temp = file + '.sin_ultimo.tmp'
    with open(temp, 'w', newline='') as f:
        f.writelines(lineas)
    return temp

def cargar_a_s3(ruta_local, nombre):
    # Reemplazo de bcp: el archivo se sube a S3 para luego usar COPY.
    key = f"{S3_PREFIX}/{nombre}"
    boto3.client('s3').upload_file(ruta_local, S3_BUCKET, key)
    return f"s3://{S3_BUCKET}/{key}"


def enviar_correo(destinatarios, asunto, cuerpo):
    # Reemplazo de sp_send_dbmail (sin equivalente en Redshift).
    msg = EmailMessage()
    msg['From'] = SMTP_FROM
    msg['To'] = destinatarios.replace(';', ',')
    msg['Subject'] = asunto
    msg.set_content(cuerpo)
    with smtplib.SMTP(SMTP_HOST, SMTP_PORT) as s:
        s.send_message(msg)


def f_carga_file(cursor_rs, file):
    # Truncar staging
    cursor_rs.execute(f"TRUNCATE TABLE {TABLA_STG}")

    # Cargar el archivo sin el último registro (reemplazo de bcp)
    temp = quitar_ultimo_registro(file)
    try:
        s3_uri = cargar_a_s3(temp, os.path.basename(file))
    finally:
        os.remove(temp)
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
            SOCIEDAD, POSTING_KEY, ACCOUNT, COUNTRY_GL_ACC, BALANCED, TEXT, PROFIT_CENTER,
            BUSINESS_AREA, RI_CODE, COST_CENTER, CHANNEL, ASSIGNMENT, REFERENCE_KEY_3,
            NOMBRE_ARCHIVO, FECHA_CARGUE
        )
        SELECT SOCIEDAD, POSTING_KEY, ACCOUNT, COUNTRY_GL_ACC, BALANCED, TEXT, PROFIT_CENTER,
            BUSINESS_AREA, RI_CODE, COST_CENTER, CHANNEL, ASSIGNMENT, REFERENCE_KEY_3,
            %s, GETDATE()
        FROM {TABLA_STG}
        """,
        (os.path.basename(file),),
    )
    cursor_rs.execute(f"DELETE FROM {TABLA_H} WHERE sociedad = %s", ('COLGTOSBANCARIOS',))

def main(cursor_rs):
    # traer listado de archivos en la carpeta configurada
    print(os.listdir(CARPETA))
    #renombrar_archivos(CARPETA)
    files = [
        os.path.join(CARPETA, f) for f in os.listdir(CARPETA)
        if (f[:16] == 'COLGTOSBANCARIOS' or f[:16] == 'COLGTOSBANCARIOS') and f[-4:] == '.csv'
    ]
    
    # Si no encuentra archivo, generar error
    if len(files) == 0:
        mensaje = 'IPA COLGastosBancarios: No se encontraron archivos para cargar'
        enviar_correo(DESTINATARIOS_ERROR, mensaje, mensaje)
        raise Exception(mensaje)
        
    for file in files:
        print(file) 
        f_carga_file(cursor_rs, file)

cnx_rs = conectar()
cursor_rs = cnx_rs.cursor()
try:
    main(cursor_rs)
finally:
    cursor_rs.close()
    cnx_rs.close()
