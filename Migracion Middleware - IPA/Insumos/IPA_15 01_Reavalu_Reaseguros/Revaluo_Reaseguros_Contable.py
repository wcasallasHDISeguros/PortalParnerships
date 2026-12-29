from to_csv_zip_shp import *

def main():
    #------------------------------------------------
    # 1.Definir periodo de generacion
    #------------------------------------------------

    #------------------------------------------------
    # Generar los archivos de validacion
    #------------------------------------------------
    sql = "select year(dateadd(d, -5, getdate())) * 100 + month(dateadd(d, -5, getdate()))"
    cursor = CNX.cursor()
    cursor.execute(sql)
    rows = cursor.fetchall()
    periodo = rows[0][0]

    #------------------------------------------------
    # 2.Generar archivos
    #------------------------------------------------
    sql = """
select a.MDSS SISTEMA
	,a.MDINT INTERFACE
	,a.MDPEK PERIODO
	,a.MDCNT FECHA
	,a.MDCO COMPANIA
	,a.MDRC RAMO_CONTABLE
	,a.MDSUL SUCURSAL_PROD
	,a.MDSUC SUCURSAL_CONTABLE
	,a.MDMCU UNIDAD_NEGOCIOS
	,a.MDDCT TIPO_DOC_CONTABLE
	,a.MDICUT TIPO_BATCH_CONT
	,a.MDLT LIBRO
	,a.MDOBJ CUENTA_LOCAL
	,a.MDSCT SUBCUENTA_LOCAL
	,a.MDDL1 DESCRIPCION_CUENTA_SUB
	,a.MDARE AFILIADO_REASEGUROS
	,a.MDCEN CODIGO_ENTIDAD
	,a.MDREA CODIGO_REASEGURADOR
	,a.MDNAT NATURALEZA_CONTABLE
	,a.MDORR ORIGEN_REASEGUROS
	,a.MDPRT CODIGO_RAMO_PRODUCTO
	,a.MDPRR RAMO_PRODUCTO_REASEGUROS
	,a.MDCOR CONCEPTO_RECAUDO
	,a.MDCIR CIA_REASEGUROS
	,a.MDPZA NUMERO_POLIZA
	,a.MDCTD CERTIFICADO_POLIZA
	,a.MDREP DOC_RECIBO_POLIZA
	,a.MDMTR TERCERO_REQUERIDO_SAP
	,a.MDTXP TIPO_ID_TERCERO
	,a.MDTXN NUM_ID_TERCERO
	,a.MDDV DIGITO_VERIFICACION
	,a.MDTCO TIPO_CONTRATO
	,a.MDACO ANO_CONTRATO
	,a.MDCON NUMERO_CONTRATO
	,a.MDVCT VERSION_CONTRATO
	,a.MDTMP TIPO_MOV_POLIZA
	,a.MDAGL AGENTE_LIDER
	,a.MDAGC AGENTE_COCORRETAJE
	,a.MDDIV FECHA_EXPEDICION
	,a.MDFIE FECHA_VIGENCIA
	,a.MDFFE FECHA_FIN_VIG
	,a.MDFIC FECHA_INICIO_DOC
	,a.MDFFC FECHA_FIN_DOC
	,a.MDFFS FECHA_SINIESTRO
	,a.MDFMV FECHA_MOVIMIENTO
	,a.MDNSN NUMERO_SINIESTRO
	,a.MDMOD MODALIDAD
	,a.MDTNV TIPO_NOV_SINIESTRO
	,a.MDTRS TIPO_RESERVA_SINIES
	,a.MDOPG ORDEN_PAGO_SINIEST
	,a.MDCPG CONCEPTO_PAGO_SINIEST
	,a.MDMCT MARCA_CATAST_SINIEST
	,a.MDCRCD MONEDA
	,a.MDAAG VALOR_RUBRO
	,a.MDTCP TIPO_ID
	,a.MDTCN NUMERO_ID
	,a.MDFUT1 FUTURO_1
	,a.MDFUT2 FUTURO_2
	,a.MDFUT3 FUTURO_3
	,a.MDFUT4 FUTURO_4
	,a.MDFGN FECHA_GENERA_INTERFACE
	,a.MDHGN HORA_GENERA_INTERFACE
	,a.MDPID PROGRAMA_INTERFACE
	,a.MDUSU USUARIO_INTERFACE
	,a.MDFCG FECHA_CARGUE_DWH
	,a.MDHCG HORA_CARGUE_DWH
from liberty.middleware.base_revaluo_reaseguros_h a
where a.mdpek = @periodo
    """

    f_xls_to_shp_v1(sql.replace('@periodo', str(periodo)), '/Financiero/Revaluo/Validacion Contable', str(periodo) + '_Revaluo_Reaseguro')

main()

