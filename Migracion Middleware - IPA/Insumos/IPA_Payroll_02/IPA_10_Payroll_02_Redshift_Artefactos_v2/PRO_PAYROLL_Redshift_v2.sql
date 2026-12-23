-- ===================================================================================
-- HDI Seguros Colombia | Proyecto Middleware | IPA-10-2 Payroll
-- Migracion SQL Server a Amazon Redshift
-- Ingeniero: Wilson Casallas Castro | Proveedor/Outsourcing: Kibernum
-- Fecha: 2026-12-23 | Procedimiento: ipa.pro_payroll
-- Base liberty, esquemas productivos.
-- Fuente: middleware.base_payroll_h (IPA-10-1); filtro por MDPEK y fecha del nombre
-- del archivo, no por fecha_cargue. Se conserva la fecha contable basada en MDCNT.
-- Se usa UPPER solo para extraer fecha del prefijo COPayroll (equivalencia con
-- REPLACE de SQL Server bajo collation case-insensitive).
-- TRUNCATE -> DELETE sin WHERE; cada CALL es atomico. No ejecutar en paralelo
-- con otros procesos que utilizan ipa.dwh_dia o las tablas de trabajo.
-- fecha_lectura: hora de Bogota sin asumir que la sesion esta en UTC.
-- Se preservan homologaciones de Payroll, valores por defecto y signo de MDAAG.
-- No se agrega agrupacion ni se modifica la granularidad original.
-- Verificar tipos y existencia de tablas en Redshift antes de ejecutar.
-- V2: se integra apoyo.fn_stripcharacters_payroll, ya creada por el usuario.
-- La equivalencia de caracteres acentuados depende de la collation de SQL Server;
-- ejecutar prueba comparativa antes de procesar el historico.
-- Los errores conservan las tres condiciones originales y muestran hasta 10 grupos.
-- La llamada a validacion pasa a SSIS (despues de exito), no se anida.
-- Adaptacion estatica; no ejecutado contra el cluster.
-- ===================================================================================

CREATE OR REPLACE PROCEDURE ipa.pro_payroll(
    p_periodo INTEGER,
    p_fecha_cargue_fuente VARCHAR(20)
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_fecha_proceso TIMESTAMP;
    v_cnt BIGINT;
    v_suma NUMERIC(38,0);
    v_detalle VARCHAR(65535);
    v_total_detalle BIGINT;
BEGIN
    v_fecha_proceso := CONVERT_TIMEZONE(
        CURRENT_SETTING('timezone'), 'America/Bogota', GETDATE()
    );

/*-------------------------------------------------------------------------------------------
LIBERTY.IPA.PRO_PAYROLL

2025/01/29 HDI MAC
	Version inicial
2025/01/24 HDI MAC
    Agregar llamado a procedimiento de validación
2025/04/01 HDI MAC
    Validar HOMOLOGA_CAMPOS_POR_CUENTA y balance
2025/06/10 HDI MAC
	Agregar correos de error
-------------------------------------------------------------------------------------------*/

/*-------------------------------------------------------------------------------------------
1.1. Borrar datos existentes (mismos filtros del SP original)
-------------------------------------------------------------------------------------------*/
RAISE INFO 'IPA.PRO_PAYROLL % / %', p_periodo, p_fecha_cargue_fuente;

DELETE FROM ipa.dwh_payroll_h
WHERE periodo_contable = p_periodo
  AND fecha_cargue_fuente = p_fecha_cargue_fuente;

-- El original elimina la secuencia por interfaz y fecha, sin filtrar periodo.
DELETE FROM ipa.secuencia_extract_id
WHERE interfaz = 'COPAYROLL'
  AND fecha_cargue_fuente = p_fecha_cargue_fuente;

/*-------------------------------------------------------------------------------------------
1.2. Insertar registro(s) de control por compania MDCO (sin homologar)
-------------------------------------------------------------------------------------------*/
INSERT INTO ipa.secuencia_extract_id (
    interfaz, extractid, periodo_contable, fecha_cargue_fuente, SAPCompanyCode
)
SELECT 'COPAYROLL',
       TO_CHAR(DATEADD(second, CAST(n.rn AS INTEGER),
           (SUBSTRING(p_fecha_cargue_fuente, 1, 4) || '-' ||
            SUBSTRING(p_fecha_cargue_fuente, 5, 2) || '-' ||
            SUBSTRING(p_fecha_cargue_fuente, 7, 2) || ' ' ||
            SUBSTRING(p_fecha_cargue_fuente, 10, 2) || ':' ||
            SUBSTRING(p_fecha_cargue_fuente, 12, 2) || ':' ||
            SUBSTRING(p_fecha_cargue_fuente, 14, 2))::TIMESTAMP
       ), 'YYYYMMDD_HH24MISS'),
       p_periodo,
       p_fecha_cargue_fuente,
       n.sapcompanycode
FROM (
    SELECT c.sapcompanycode,
           ROW_NUMBER() OVER (ORDER BY c.sapcompanycode NULLS FIRST) - 1 AS rn
    FROM (
        SELECT DISTINCT b.mdco AS sapcompanycode
        FROM middleware.base_payroll_h b
        WHERE CAST(b.mdpek AS INTEGER) = p_periodo
          AND LEFT(REPLACE(UPPER(b.nombre_archivo), 'COPAYROLL', ''), 8) || '_' || RIGHT(LEFT(REPLACE(UPPER(b.nombre_archivo), 'COPAYROLL', ''), 14), 6) = p_fecha_cargue_fuente
    ) c
) n;

/*-------------------------------------------------------------------------------------------
1.3. Quitar caracteres fuera del conjunto permitido en TEXTO
-------------------------------------------------------------------------------------------*/
-- Se conoce el cuerpo original: PATINDEX + STUFF en un WHILE.
-- La UDF especializada de Payroll implementa el mismo patron mediante REGEXP_REPLACE.
-- Conserva letras ASCII, digitos, guion, parentesis, punto, /, *, _, espacio.
-- No translitera tildes. Validar equivalencia con la collation de SQL Server.
-- Como el original, el UPDATE alcanza TODO el historico.
UPDATE middleware.base_payroll_h
SET texto = apoyo.fn_stripcharacters_payroll(texto)
WHERE texto ~ '[^a-zA-Z0-9()./*_ -]';

/*-------------------------------------------------------------------------------------------
2.Cargue data
-------------------------------------------------------------------------------------------*/
DELETE FROM ipa.dwh_dia;

insert into ipa.dwh_dia (
	SAPExtractName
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
	,SAPAssignmentNumber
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
	,fecha_lectura
	,fecha_cargue_fuente
	,periodo_contable
)
select 'COPayroll' SAPExtractName
	,ex.ExtractID
	,CAST(ROW_NUMBER() OVER (PARTITION BY CAST(b.mdfcg AS VARCHAR(32)) || '_' || RIGHT('0' || CAST(b.mdhcg AS VARCHAR(32)), 6), ex.ExtractID ORDER BY b.mdcrcd NULLS FIRST) - 1 AS VARCHAR(64)) SAPSequence
	,0 SAPRecordCount
	,'' SAPTransactionCode
	,'' SAPLedger
	,b.mdco SAPCompanyCode
	,b.SAPDocumentDate -- Original: fecha contable MDCNT, formato YYYYMMDD 
	,b.SAPPostingDate -- Original: CASE de fecha de contabilizacion, conservado
	,'' SAPExchangeRate
	,'YI' SAPDocumentType
	,ex.ExtractID SAPReference
	,b.mdcrcd SAPCurrencyKey
	,'COPayroll' SAPDocumentHeaderText
	,'' SAPReversalReason
	,'' SAPReversalDate
	,hg.Mapped_SAPGLAccount SAPGLAccount
	,hc.Mapped_SAPBusinessArea SAPBusinessArea
	,'' SAPProfitCenter
	,hc.Mapped_SAPCostCenter SAPCostCenter
	,'' SAPTradingPartner
	,'' SAPTransactionType
	,CAST(b.SAPAmount AS VARCHAR(64)) SAPAmount
	,'' SAPAmountInLocalCurrency
	,'' SAPAmountInSecondLocalCurrency
	,'' SAPAmountInThirdLocalCurrency
	,'-1' SAPAssignmentNumber
	,b.texto SAPItemText
	,'' SAPTaxCode
	,'' SAPRICode
	,'' SAPUnderwritingYear
	,'' SAPAccidentYear
	,'' SAPRiskLocation
	,'' SAPCATCode
	,'' SAPASLOB
	,'' SAPMovementType
	,'' SAPCYPY
	,'' SAPRLOB
	,'' SAPChannel
	,b.cuif SAPCountryGLAccount
	,'' SAPCodeBlock1

	,v_fecha_proceso AS fecha_lectura
	,fecha_hora_archivo fecha_cargue_fuente

	,CAST(b.periodo_archivo AS INTEGER) periodo_contable
from (
		select c.*
			,(CASE WHEN c.mdnat = 'H' THEN -1 ELSE 1 END) * CAST(c.mdaag AS NUMERIC(18,0)) SAPAmount
			,TO_CHAR(c.fecha_archivo, 'YYYYMMDD') SAPDocumentDate
			,case
				when CAST(c.periodo_archivo AS INTEGER) < CAST(c.mdpek AS INTEGER) --Seguridad Social
					then CAST(c.mdpek AS VARCHAR(6)) || '01'
				when CAST(TO_CHAR(c.fecha_archivo, 'YYYYMM') AS INTEGER) = CAST(c.mdpek AS INTEGER) 
					then TO_CHAR(c.fecha_archivo, 'YYYYMMDD')
				else TO_CHAR(DATEADD(day, -1, DATE_TRUNC('month', c.fecha_archivo)), 'YYYYMMDD')
			end SAPPostingDate
		from (
				select *
					,CAST(mdcnt AS DATE) fecha_archivo
					,LEFT(REPLACE(UPPER(nombre_archivo), 'COPAYROLL', ''), 8) || '_' || RIGHT(LEFT(REPLACE(UPPER(nombre_archivo), 'COPAYROLL', ''), 14), 6) fecha_hora_archivo
					,mdpek periodo_archivo
				from middleware.base_payroll_h
			) c
			where CAST(c.periodo_archivo AS INTEGER) = p_periodo 
			and c.fecha_hora_archivo = p_fecha_cargue_fuente
	) b
left join ipa.homologa_coa_gl_account_payroll hg
	on b.codigo_sap = hg.codigo_sap
	and b.mdnat = hg.mdnat
left join ipa.homologa_cost_center_payroll hc
	on b.mdrc = hc.mdrc
join ipa.secuencia_extract_id ex
	on ex.interfaz = 'COPAYROLL'
	and ex.periodo_contable = p_periodo
	and ex.fecha_cargue_fuente = p_fecha_cargue_fuente
	and ex.SAPCompanyCode = b.mdco
where b.SAPAmount <> 0;

/*-------------------------------------------------------------------------------------------
2.1. Abortar si hay GLAccount nulo (misma condicion original).
-------------------------------------------------------------------------------------------*/
    SELECT COUNT(*) INTO v_cnt
    FROM ipa.dwh_dia
    WHERE sapglaccount IS NULL;

    IF v_cnt > 0 THEN
        -- El mapeo Payroll se hace por CODIGO_SAP y MDNAT. Grupos fuente candidatos;
        -- el conteo de DWH puede diferir si otra homologacion multiplica registros.
        SELECT COALESCE(LISTAGG(
                   'Cia SAP=' || COALESCE(CAST(mdco AS VARCHAR(32)), '(nulo)')
                   || '; CUIF=' || COALESCE(CAST(cuif AS VARCHAR(48)), '(nulo)')
                   || '; Codigo SAP=' || COALESCE(CAST(codigo_sap AS VARCHAR(48)), '(nulo)')
                   || '; MDNAT=' || COALESCE(CAST(mdnat AS VARCHAR(12)), '(nulo)')
                   || '; Moneda=' || COALESCE(CAST(mdcrcd AS VARCHAR(16)), '(nulo)')
                   || '; Reg fuente=' || CAST(registros AS VARCHAR(32))
                   || '; Valor=' || COALESCE(CAST(valor AS VARCHAR(64)), '(nulo)'),
                   ' | ') WITHIN GROUP (ORDER BY rn), '(sin detalle)'),
               COALESCE(MAX(total_grupos), 0)
        INTO v_detalle, v_total_detalle
        FROM (
            SELECT f.*, COUNT(*) OVER () AS total_grupos,
                   ROW_NUMBER() OVER (ORDER BY mdco, cuif, codigo_sap, mdnat, mdcrcd) AS rn
            FROM (
                SELECT b.mdco, b.cuif, b.codigo_sap, b.mdnat, b.mdcrcd,
                       COUNT(*) AS registros,
                       SUM((CASE WHEN b.mdnat = 'H' THEN -1 ELSE 1 END)
                           * CAST(b.mdaag AS NUMERIC(18,0))) AS valor
                FROM middleware.base_payroll_h b
                LEFT JOIN ipa.homologa_coa_gl_account_payroll hg
                    ON b.codigo_sap = hg.codigo_sap AND b.mdnat = hg.mdnat
                JOIN ipa.secuencia_extract_id ex
                    ON ex.interfaz = 'COPAYROLL'
                   AND ex.periodo_contable = p_periodo
                   AND ex.fecha_cargue_fuente = p_fecha_cargue_fuente
                   AND ex.sapcompanycode = b.mdco
                WHERE CAST(b.mdpek AS INTEGER) = p_periodo
                  AND LEFT(REPLACE(UPPER(b.nombre_archivo), 'COPAYROLL', ''), 8) || '_' || RIGHT(LEFT(REPLACE(UPPER(b.nombre_archivo), 'COPAYROLL', ''), 14), 6) = p_fecha_cargue_fuente
                  AND CAST(b.mdaag AS NUMERIC(18,0)) <> 0
                  AND hg.mapped_sapglaccount IS NULL
                GROUP BY b.mdco, b.cuif, b.codigo_sap, b.mdnat, b.mdcrcd
            ) f
        ) numerados
        WHERE rn <= 10;

        RAISE EXCEPTION 'ERROR IPA PAYROLL - GLAccount vacio. Periodo %, fecha fuente %, filas DWH sin cuenta SAP %, grupos candidatos fuente % (max. 10): %',
            p_periodo, p_fecha_cargue_fuente, v_cnt, v_total_detalle, v_detalle;
    END IF;

/*-------------------------------------------------------------------------------------------
2.2. Abortar si faltan combinaciones GLAccount/CompanyCode en HOMOLOGA_CAMPOS_POR_CUENTA
-------------------------------------------------------------------------------------------*/
    SELECT COUNT(*) INTO v_cnt
    FROM (
        SELECT DISTINCT a.sapglaccount, a.sapcompanycode
        FROM ipa.dwh_dia a
        LEFT JOIN ipa.homologa_campos_por_cuenta cc
            ON a.sapglaccount = cc.sapglaccount
           AND a.sapcompanycode = cc.sapcompanycode
        WHERE cc.sapglaccount IS NULL
    ) e;

    IF v_cnt > 0 THEN
        -- Mostrar las mismas combinaciones SAP/compania del control original,
        -- enriquecidas con cantidad de filas e importe de DWH_DIA.
        SELECT COALESCE(LISTAGG(
                   'GLAccount=' || COALESCE(CAST(sapglaccount AS VARCHAR(32)), '(nulo)')
                   || '; Cia SAP=' || COALESCE(CAST(sapcompanycode AS VARCHAR(32)), '(nulo)')
                   || '; Reg DWH=' || CAST(registros AS VARCHAR(32))
                   || '; Valor=' || COALESCE(CAST(valor AS VARCHAR(64)), '(nulo)'),
                   ' | '
               ) WITHIN GROUP (ORDER BY rn), '(sin detalle)')
        INTO v_detalle
        FROM (
            SELECT f.*,
                   ROW_NUMBER() OVER (ORDER BY sapcompanycode, sapglaccount) AS rn
            FROM (
                    SELECT a.sapglaccount, a.sapcompanycode,
                           COUNT(*) AS registros,
                           SUM(CAST(a.sapamount AS NUMERIC(18,0))) AS valor
                    FROM ipa.dwh_dia a
                    LEFT JOIN ipa.homologa_campos_por_cuenta cc
                        ON a.sapglaccount = cc.sapglaccount
                       AND a.sapcompanycode = cc.sapcompanycode
                    WHERE cc.sapglaccount IS NULL
                    GROUP BY a.sapglaccount, a.sapcompanycode
                ) f
        ) numerados
        WHERE rn <= 10;

        RAISE EXCEPTION 'ERROR IPA PAYROLL - Homologa Campos por Cuenta. Periodo %, fecha fuente %, combinaciones sin homologar % (max. 10): %',
            p_periodo, p_fecha_cargue_fuente, v_cnt, v_detalle;
    END IF;

/*-------------------------------------------------------------------------------------------
2.3. Abortar si la sumatoria de SAPAmount de toda la interfaz es distinta de cero
-------------------------------------------------------------------------------------------*/
    SELECT SUM(CAST(sapamount AS NUMERIC(18,0))) INTO v_suma
    FROM ipa.dwh_dia;

    IF v_suma <> 0 THEN
        -- Conservar la suma GLOBAL como condicion. Los saldos individuales no son
        -- errores por si mismos: solo se muestran para facilitar el diagnostico.
        SELECT COALESCE(LISTAGG(
                   'GLAccount=' || COALESCE(CAST(sapglaccount AS VARCHAR(32)), '(nulo)')
                   || '; Reg DWH=' || CAST(registros AS VARCHAR(32))
                   || '; Saldo=' || COALESCE(CAST(saldo AS VARCHAR(64)), '(nulo)'),
                   ' | '
               ) WITHIN GROUP (ORDER BY rn), '(sin detalle)'),
               COALESCE(MAX(total_grupos), 0)
        INTO v_detalle, v_total_detalle
        FROM (
            SELECT s.*,
                   COUNT(*) OVER () AS total_grupos,
                   ROW_NUMBER() OVER (
                       ORDER BY ABS(saldo) DESC NULLS LAST, sapglaccount
                   ) AS rn
            FROM (
                    SELECT sapglaccount,
                           COUNT(*) AS registros,
                           SUM(CAST(sapamount AS NUMERIC(18,0))) AS saldo
                    FROM ipa.dwh_dia
                    GROUP BY sapglaccount
                ) s
        ) numerados
        WHERE rn <= 10;

        RAISE EXCEPTION 'ERROR IPA PAYROLL - Interfaz no balanceada. Periodo %, fecha fuente %, suma SAPAmount %, cuentas % (max. 10 mayores saldos absolutos): %',
            p_periodo, p_fecha_cargue_fuente, v_suma, v_total_detalle, v_detalle;
    END IF;

/*-------------------------------------------------------------------------------------------
3.Trae valores por defecto
-------------------------------------------------------------------------------------------*/
DELETE FROM ipa.dwh_payroll_dia;

insert into ipa.dwh_payroll_dia (
	SAPExtractName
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
	,SAPAssignmentNumber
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
	,fecha_lectura
	,fecha_cargue_fuente
	,periodo_contable
)
select a.SAPExtractName
	,a.ExtractID
	,a.SAPSequence
	,CAST((select count(1) from ipa.dwh_dia b where a.fecha_cargue_fuente = b.fecha_cargue_fuente and a.extractid = b.extractid) AS INTEGER) SAPRecordCount
	,a.SAPTransactionCode
	,a.SAPLedger
	,a.SAPCompanyCode
	,a.SAPDocumentDate
	,a.SAPPostingDate
	,a.SAPExchangeRate
	,a.SAPDocumentType
	,a.SAPReference
	,a.SAPCurrencyKey
	,a.SAPDocumentHeaderText
	,a.SAPReversalReason
	,a.SAPReversalDate
	,a.SAPGLAccount
	,case
		when COALESCE(cc.SAPBusinessArea, '-') = '' then ''
		when COALESCE(cc.SAPBusinessArea, '-') in ('O', 'R') and COALESCE(a.SAPBusinessArea, '') = '' then vd.SAPBusinessArea
		else a.SAPBusinessArea
	end SAPBusinessArea
	,case
		when COALESCE(cc.SAPProfitCenter, '-') = '' then ''
		when COALESCE(cc.SAPProfitCenter, '-') in ('O', 'R') and COALESCE(a.SAPProfitCenter, '') = '' then vd.SAPProfitCenter
		else a.SAPProfitCenter
	end SAPProfitCenter
	,case
		when COALESCE(cc.SAPCostCenter, '-') = '' then ''
		when COALESCE(cc.SAPCostCenter, '-') in ('O', 'R') and COALESCE(a.SAPCostCenter, '') = '' then vd.SAPCostCenter
		else a.SAPCostCenter
	end SAPCostCenter
	,case
		when COALESCE(cc.SAPTradingPartner, '-') = '' then ''
		when COALESCE(cc.SAPTradingPartner, '-') in ('O', 'R') and COALESCE(a.SAPTradingPartner, '') = '' then vd.SAPTradingPartner
		else a.SAPTradingPartner
	end SAPTradingPartner
	,case
		when COALESCE(cc.SAPTransactionType, '-') = '' then ''
		when COALESCE(cc.SAPTransactionType, '-') in ('O', 'R') and COALESCE(a.SAPTransactionType, '') = '' then vd.SAPTransactionType
		else a.SAPTransactionType
	end SAPTransactionType
	,a.SAPAmount
	,a.SAPAmountInLocalCurrency
	,a.SAPAmountInSecondLocalCurrency
	,a.SAPAmountInThirdLocalCurrency
	,case
		when COALESCE(cc.SAPAssignmentNumber, '-') = '' then ''
		when COALESCE(cc.SAPAssignmentNumber, '-') in ('O', 'R') and COALESCE(a.SAPAssignmentNumber, '') = '' then vd.SAPAssignmentNumber
		else a.SAPAssignmentNumber
	end SAPAssignmentNumber
	,a.SAPItemText
	,a.SAPTaxCode
	,case
		when COALESCE(cc.SAPRICode, '-') = '' then ''
		when COALESCE(cc.SAPRICode, '-') in ('O', 'R') and COALESCE(a.SAPRICode, '') = '' then vd.SAPRICode
		else a.SAPRICode
	end SAPRICode
	,case
		when COALESCE(cc.SAPUnderwritingYear, '-') = '' then ''
		when COALESCE(cc.SAPUnderwritingYear, '-') in ('O', 'R') and COALESCE(a.SAPUnderwritingYear, '') = '' then vd.SAPUnderwritingYear
		else a.SAPUnderwritingYear
	end SAPUnderwritingYear
	,case
		when COALESCE(cc.SAPAccidentYear, '-') = '' then ''
		when COALESCE(cc.SAPAccidentYear, '-') in ('O', 'R') and COALESCE(a.SAPAccidentYear, '') = '' then vd.SAPAccidentYear
		else a.SAPAccidentYear
	end SAPAccidentYear
	,case
		when COALESCE(cc.SAPRiskLocation, '-') = '' then ''
		when COALESCE(cc.SAPRiskLocation, '-') in ('O', 'R') and COALESCE(a.SAPRiskLocation, '') = '' then vd.SAPRiskLocation
		else a.SAPRiskLocation
	end SAPRiskLocation
	,case
		when COALESCE(cc.SAPCATCode, '-') = '' then ''
		when COALESCE(cc.SAPCATCode, '-') in ('O', 'R') and COALESCE(a.SAPCATCode, '') = '' then vd.SAPCATCode
		else a.SAPCATCode
	end SAPCATCode
	,case
		when COALESCE(cc.SAPASLOB, '-') = '' then ''
		when COALESCE(cc.SAPASLOB, '-') in ('O', 'R') and COALESCE(a.SAPASLOB, '') = '' then vd.SAPASLOB
		else a.SAPASLOB
	end SAPASLOB
	,case
		when COALESCE(cc.SAPMovementType, '-') = '' then ''
		when COALESCE(cc.SAPMovementType, '-') in ('O', 'R') and COALESCE(a.SAPMovementType, '') = '' then vd.SAPMovementType
		else a.SAPMovementType
	end SAPMovementType
	,case
		when COALESCE(cc.SAPCYPY, '-') = '' then ''
		when COALESCE(cc.SAPCYPY, '-') in ('O', 'R') and COALESCE(a.SAPCYPY, '') = '' then vd.SAPCYPY
		else a.SAPCYPY
	end SAPCYPY
	,case
		when COALESCE(cc.SAPRLOB, '-') = '' then ''
		when COALESCE(cc.SAPRLOB, '-') in ('O', 'R') and COALESCE(a.SAPRLOB, '') = '' then vd.SAPRLOB
		else a.SAPRLOB
	end SAPRLOB
	,case
		when COALESCE(cc.SAPChannel, '-') = '' then ''
		when COALESCE(cc.SAPChannel, '-') in ('O', 'R') and COALESCE(a.SAPChannel, '') = '' then vd.SAPChannel
		else a.SAPChannel
	end SAPChannel
	,case
		when COALESCE(cc.SAPCountryGLAccount, '-') = '' then ''
		when COALESCE(cc.SAPCountryGLAccount, '-') in ('O', 'R') and COALESCE(a.SAPCountryGLAccount, '') = '' then vd.SAPCountryGLAccount
		else a.SAPCountryGLAccount
	end SAPCountryGLAccount
	,case
		when COALESCE(cc.SAPCodeBlock1, '-') = '' then ''
		when COALESCE(cc.SAPCodeBlock1, '-') in ('O', 'R') and COALESCE(a.SAPCodeBlock1, '') = '' then vd.SAPCodeBlock1
		else a.SAPCodeBlock1
	end SAPCodeBlock1
	,a.fecha_lectura
	,a.fecha_cargue_fuente
	,a.periodo_contable
from ipa.dwh_dia a
join ipa.homologa_campos_por_cuenta cc
	on a.SAPGLAccount = cc.SAPGLAccount
	and a.SAPCompanyCode = cc.SAPCompanyCode
join ipa.homologa_valores_default vd
	on vd.SAPExtractName = 'COPayroll'
;



/*-------------------------------------------------------------------------------------------
4.Registro datos historicos
-------------------------------------------------------------------------------------------*/
insert into ipa.dwh_payroll_h (
	SAPExtractName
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
	,SAPAssignmentNumber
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
	,fecha_lectura
	,fecha_cargue_fuente
	,periodo_contable
)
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
	,SAPAssignmentNumber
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
	,fecha_lectura
	,fecha_cargue_fuente
	,periodo_contable
from ipa.dwh_payroll_dia;

/*-------------------------------------------------------------------------------------------
5. Llamar procedimiento de validacion
-------------------------------------------------------------------------------------------*/
-- Se ejecuta desde SSIS despues del exito de este CALL, con los mismos parametros:
-- CALL ipa.pro_payroll_valida(p_periodo, p_fecha_cargue_fuente);
END;
$$;
