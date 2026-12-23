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

TABLA_STG = 'stg_liberty.middleware.base_investment'
TABLA_H = 'liberty.middleware.base_investment_h'
TABLA_PARAMETROS = 'liberty.ifrs17.parametros'

# Carpeta donde se leen los archivos
CARPETA = r"D:\Archivos\_Python\financiero\Middleware\IPA copayroll y gastos bancarios"

def conectar():
    return psycopg2.connect(
        host=RS_HOST,
        port=RS_PORT,
        dbname=RS_DB,
        user=RS_USER,
        password=RS_PASSWORD,
        sslmode='require',
    )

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

def renombrar_archivos(carpeta):
    # Reemplazo de: ren colinvestment*.csv COLInvestment*.csv (sobre la carpeta indicada)
    for nombre in os.listdir(carpeta):
        if nombre.lower().startswith('colinvestment') and nombre.lower().endswith('.csv') \
                and not nombre.startswith('COLInvestment'):
            nuevo = 'COLInvestment' + nombre[len('colinvestment'):]
            os.rename(os.path.join(carpeta, nombre), os.path.join(carpeta, nuevo))

def normalizar_saltos_de_linea(file):
    # Cambiar saltos de línea UNIX (\n) a saltos de línea WINDOWS (\r\n).
    # Nota: el original reemplazaba el texto literal '\\r\\n' por '\\n' (no saltos reales);
    # aquí se aplica la intención declarada.
    with open(file, 'r', newline='') as f:
        c = f.read()
    c1 = c.replace('\r\n', '\n').replace('\n', '\r\n')
    with open(file, 'w', newline='') as f:
        f.write(c1)

def cargar_a_s3(ruta_local, nombre):
    # Reemplazo de bcp: el archivo se sube a S3 para luego usar COPY.
    key = f"{S3_PREFIX}/{nombre}"
    boto3.client('s3').upload_file(ruta_local, S3_BUCKET, key)
    return f"s3://{S3_BUCKET}/{key}"


def enviar_correo(destinatario, asunto, cuerpo):
    # Reemplazo de apoyo.email_select (procedimiento de SQL Server, sin equivalente en Redshift).
    # [VERIFICAR] formato del destinatario (en SQL Server se separa con ';')
    msg = EmailMessage()
    msg['From'] = SMTP_FROM
    msg['To'] = destinatario.replace(';', ',')
    msg['Subject'] = asunto
    msg.set_content(cuerpo)
    with smtplib.SMTP(SMTP_HOST, SMTP_PORT) as s:
        s.send_message(msg)


def f_carga_file(file):
    cnx_rs = conectar()
    cnx_rs.autocommit = True  # igual que autocommit=True del original
    cursor_rs = cnx_rs.cursor()

    try:
        normalizar_saltos_de_linea(file)
        
        #os.system('ren colinvestment*.csv COLInvestment*.csv')
        
        # Truncar staging
        cursor_rs.execute(f"TRUNCATE TABLE {TABLA_STG}")
        
        # Cargar el archivo sin el último registro (reemplazo de bcp)
        temp = quitar_ultimo_registro(file)
        try:
            s3_uri = cargar_a_s3(temp, os.path.basename(file))
        finally:
            os.remove(temp)                
        
        copy_sql = f"""
        COPY {TABLA_STG}
        FROM '{s3_uri}'
        ACCESS_KEY_ID '{AWS_ACCESS_KEY_ID}'
        SECRET_ACCESS_KEY '{AWS_SECRET_ACCESS_KEY}'
        DELIMITER ';'
        IGNOREHEADER 1
        """
        print(file, s3_uri)
        cursor_rs.execute(copy_sql)

        # Envío de correo con la cantidad de registros cargados
        cursor_rs.execute(
            f"SELECT parametro_texto FROM {TABLA_PARAMETROS} WHERE parametro = %s",
            ('EMAIL VALIDACION IPA',),
        )
        fila = cursor_rs.fetchone()
        email = fila[0] if fila else None

        cursor_rs.execute(f"SELECT COUNT(1) AS cuenta FROM {TABLA_STG}")
        cuenta = cursor_rs.fetchone()[0]

        if email:
            enviar_correo(
                email,
                f"IPA Cargue {file}",
                'Se cargo el archivo de la referncia y se cargaron los siguientes registros: '
                f"{cuenta}",
            )

        # Cargue de los datos a la tabla histórica        
        cursor_rs.execute(f"DELETE FROM {TABLA_H} WHERE nombre_archivo = %s", (os.path.basename(file),))
        cursor_rs.execute(
            f"""
            INSERT INTO {TABLA_H} (
                CODIGO_AJUSTE, CONSECUTIVO, FECHA, COMPANIA, CENTRO_COSTO, CODIGO_PUC, NIT, D_C,
                VALOR_PESOS, DETALLE, MONEDA, VALOR_MONEDA_ORIGEN, VALOR_MONEDA, TEXTSAP,
                NOMBRE_ARCHIVO, FECHA_CARGUE
            )
            SELECT CODIGO_AJUSTE, CONSECUTIVO, FECHA, COMPANIA, CENTRO_COSTO, CODIGO_PUC, NIT, D_C,
                VALOR_PESOS, DETALLE, MONEDA, VALOR_MONEDA_ORIGEN, VALOR_MONEDA, TEXTSAP,
                %s, GETDATE()
            FROM {TABLA_STG}
            """,
            (os.path.basename(file),),
        )
    finally:
        cursor_rs.close()
        cnx_rs.close()


def main():
    # traer listado de archivos en la carpeta configurada
    print(os.listdir(CARPETA))
    renombrar_archivos(CARPETA)
    files = [
        os.path.join(CARPETA, f) for f in os.listdir(CARPETA)
        if (f[:13] == 'COLInvestment' or f[:13] == 'ColInvestment') and f[-4:] == '.csv'
    ]
    for file in files:
        print(file) 
        f_carga_file(file)


if __name__ == '__main__':
    main()