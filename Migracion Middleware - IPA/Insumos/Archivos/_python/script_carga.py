import os
import boto3
from botocore.exceptions import ClientError
import psycopg2
import sys
from datetime import datetime
from zoneinfo import ZoneInfo
from upload import upload_to_s3
from upload import run_copy
from upload import delete_files

# ==========================
# CONFIGURACIÓN
# ==========================
LOCAL_PATH = sys.argv[1]
S3_PREFIX = f"CARGA/{sys.argv[3]}"
REDSHIFT_DATABASE = sys.argv[2]
PACKAGE = sys.argv[3]
  
# ==========================
# PROCESO PRINCIPAL
# ==========================
def process_csv_files():
    try:
        files_to_process = []
        
        # ✅ Caso 1: es una carpeta
        if os.path.isdir(LOCAL_PATH):
            files_to_process = [
                os.path.join(LOCAL_PATH, f)
                for f in os.listdir(LOCAL_PATH)
                if f.lower().endswith(".csv")
            ]

        # ✅ Caso 2: es un archivo
        elif os.path.isfile(LOCAL_PATH):
            if not LOCAL_PATH.lower().endswith(".csv"):
                raise ValueError("El archivo debe ser .csv")
            files_to_process = [LOCAL_PATH]

        else:
            raise FileNotFoundError(f"La ruta no existe: {LOCAL_PATH}")

        # ✅ Lógica común
        for local_file in files_to_process:
            file_name = os.path.basename(local_file)
            table_name = os.path.splitext(file_name)[0]
            
            print(f"\nProcesando archivo: {file_name}")
            print(f"Tabla destino   : {table_name}")
            
            upload_to_s3(local_file, file_name, PACKAGE)
            run_copy(table_name, file_name, PACKAGE, REDSHIFT_DATABASE, False)
            delete_files(local_file, PACKAGE, file_name)
    except Exception as e:
        print(f'ERROR: {e}')

if __name__ == "__main__":
    process_csv_files()