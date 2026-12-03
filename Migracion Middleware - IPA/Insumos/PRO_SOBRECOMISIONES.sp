/*-------------------------------------------------------------------------------
1.Generar listado de procedimientos a ejecutar
-------------------------------------------------------------------------------*/
drop table if exists #sqls
;
select b.periodo_contable
	,b.fecha_cargue_fuente
	,'exec ipa.pro_sobrecomisiones ' + convert(varchar, b.periodo_contable) + ', ''' + b.fecha_cargue_fuente + '''' sql
into #sqls
from (
		select distinct
			format (b.fecha_ejecucion_dwh, 'yyyyMMdd_HHmmss') fecha_cargue_fuente
			,b.periodo_contable
		from liberty.middleware.dwh_sobrecomisiones_dia b
	) b
left join liberty.ipa.secuencia_extract_id e
	on b.periodo_contable = e.periodo_contable
	and b.fecha_cargue_fuente = e.fecha_cargue_fuente
	and e.interfaz = 'COLSOBRECOMISIONES'

--select *from #sqls

/*-------------------------------------------------------------------------------
2.Ejecutar procedimientos de cargue
-------------------------------------------------------------------------------*/
declare @sql nvarchar(4000)

while exists(select * from #sqls)
begin
	select top 1 @sql = sql
	from #sqls

	print(@sql)
	exec (@sql)

	delete a
	from #sqls a
	where a.sql = @sql
end