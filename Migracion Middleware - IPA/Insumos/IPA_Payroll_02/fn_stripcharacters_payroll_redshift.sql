
CREATE OR REPLACE FUNCTION apoyo.fn_stripcharacters_payroll(
    VARCHAR
)
RETURNS VARCHAR
IMMUTABLE
AS $$
    SELECT REGEXP_REPLACE(
        $1,
        '[^a-zA-Z0-9()./*_ -]',
        ''
    )
$$ LANGUAGE SQL;