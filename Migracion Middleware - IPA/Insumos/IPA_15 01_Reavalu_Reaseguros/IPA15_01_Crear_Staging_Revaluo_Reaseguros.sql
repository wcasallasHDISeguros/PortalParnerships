-- IPA-15 | Task 15_1 - staging para las 3 extracciones OPENQUERY.
-- Ejecutar conectado a la base stg_liberty, esquema middleware.
-- Los tipos de datos se tomaron de #data_xl, #data_1 y #cont_rea_np_pg
-- del SP original SQL Server. periodo_carga identifica el periodo analizado.
-- NO se eliminan ni se modifican las tablas existentes.

CREATE TABLE IF NOT EXISTS middleware.revaluo_reaseguro_xl (
    periodo_carga INTEGER NOT NULL,
    concepto varchar(50)
    	,periodo_contable_analisis int
    	,periodo_contable int
    	,cod_reasegurador int
    	,reasegurador varchar(100)
    	,ramo_prod varchar(20)
    	,contrato varchar(20)
        ,valor numeric(34, 6)
        ,valor_pesos numeric(34, 2)
    	,trm_emision numeric(34, 2)
) DISTSTYLE AUTO;

CREATE TABLE IF NOT EXISTS middleware.revaluo_reaseguro_np_pg_tecnico (
    periodo_carga INTEGER NOT NULL,
    concepto varchar(50)
    	,periodo_contable_analisis int
    	,periodo_contable int
    	,cod_reasegurador int
    	,reasegurador varchar(100)
    	,ramo_prod varchar(20)
    	,corredor int
    	,tipo_contrato varchar(2)
    	,contrato int
      ,valor numeric(34, 6)
      ,valor_pesos numeric(34, 2)
    	,trm_emision numeric(34, 2)
) DISTSTYLE AUTO;

CREATE TABLE IF NOT EXISTS middleware.revaluo_reaseguro_np_pg_contable (
    periodo_carga INTEGER NOT NULL,
    mdrc int
    	, mdsul int
    	, mdsuc int
    	, mdco int
    	, mdobj varchar(10)
    	, mdsct varchar(10)
    	, mdtco int
      , mdpek int
    	, mdaag numeric(18,0)
    	, llave int
) DISTSTYLE AUTO;

-- Control: una fila por periodo aun si alguna extraccion retorna cero filas.
CREATE TABLE IF NOT EXISTS middleware.revaluo_reaseguro_control_extraccion (
    periodo_carga INTEGER NOT NULL,
    filas_xl BIGINT NOT NULL,
    filas_np_pg_tecnico BIGINT NOT NULL,
    filas_np_pg_contable BIGINT NOT NULL,
    fecha_cargue TIMESTAMP NOT NULL
) DISTSTYLE AUTO;

-- El usuario de SSIS/Python debe tener SELECT, INSERT, DELETE en estas tablas.
-- Si fueron creadas por otro usuario, solicitar los permisos al administrador.
