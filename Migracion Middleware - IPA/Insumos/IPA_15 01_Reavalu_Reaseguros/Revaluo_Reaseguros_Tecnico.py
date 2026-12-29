from to_csv_zip_shp import *

def main():
    #------------------------------------------------
    # 1.Definir periodo de generacion
    #------------------------------------------------

        #------------------------------------------------
    # Generar los archivos de las interfases de Reaseguros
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
select a.periodo_contable_analisis
	,a.concepto
	,a.cuenta_origen
	,a.ramo_prod 
	,r.desc_ramo_prod 
	,case
		when a.tipo_contrato = 'P' then 'Proporcional'
		when a.tipo_contrato = 'F' then 'Facultativo'
		else 'XL'
	end tipo_contrato
	,a.contrato
	,a.cod_reasegurador
	,a.reasegurador
	,sum(a.valor) valor
	,sum(a.valor_pesos) valor_pesos
	,a.fecha_revaluo
	,a.trm_cierre
	,sum(a.saldo_revaluado) saldo_revaluado
	,sum(a.valor_revaluo) valor_Revaluo
from liberty.financiero.revaluo_reaseguros a
left join liberty.apoyo.dwh_sbu_ramo_prod r
	on a.ramo_prod = r.ramo_prod
where a.periodo_contable_analisis = @periodo
group by a.periodo_contable_analisis
	,a.concepto
	,a.cuenta_origen
	,a.ramo_prod
	,r.desc_ramo_prod
	,case
		when a.tipo_contrato = 'P' then 'Proporcional'
		when a.tipo_contrato = 'F' then 'Facultativo'
		else 'XL'
	end 
	,a.contrato
	,a.cod_reasegurador
	,a.reasegurador
	,a.fecha_revaluo
	,a.trm_cierre
    """

    f_xls_to_shp_v1(sql.replace('@periodo', str(periodo)), '/Financiero/Revaluo/Reaseguros', 'Tecnico_Revaluo_Reaseguros_' + str(periodo))

main()

