-- 02_target_metrics_proc.sql  (Snowflake)
-- Computes the SAME metrics as sqlserver/01_source_metrics.sql on the Snowflake tables.
-- One scan per table (OBJECT_CONSTRUCT + FLATTEN), errors logged per table and skipped.
--
-- Usage:
--   CALL DWH_MIG.RECON.SP_COMPUTE_TARGET_METRICS('2026-01-pilot-sales', 'DWH_RAW', 'SALES', '%');
--                                                 run id                 database   schema    table (ILIKE)
--
-- Run it on a warehouse sized for the data (MEDIUM/LARGE for big tables); it reads only
-- the columns it needs.
--
-- Limits: very wide tables (several hundred columns) may exceed the maximum number of
-- function arguments; those land in RUN_ERRORS and should be split.
-- Case/column names: Snowflake names are compared UPPER-cased against the source.

USE ROLE DWH_MIGRATION;
USE SCHEMA DWH_MIG.RECON;

CREATE OR REPLACE PROCEDURE SP_COMPUTE_TARGET_METRICS(
    P_RUN_ID      VARCHAR,
    P_DATABASE    VARCHAR,
    P_SCHEMA_LIKE VARCHAR,
    P_TABLE_LIKE  VARCHAR
)
RETURNS VARCHAR
LANGUAGE SQL
EXECUTE AS CALLER
AS
$$
DECLARE
  v_tables  RESULTSET;
  v_schema  VARCHAR;
  v_table   VARCHAR;
  v_frags   VARCHAR;
  v_sql     VARCHAR;
  v_ok      NUMBER DEFAULT 0;
  v_failed  NUMBER DEFAULT 0;
BEGIN
  -- Re-runnable: clear any previous results for this run id
  DELETE FROM DWH_MIG.RECON.TARGET_METRICS WHERE RUN_ID = :P_RUN_ID;
  DELETE FROM DWH_MIG.RECON.RUN_ERRORS     WHERE RUN_ID = :P_RUN_ID AND SIDE = 'TARGET';

  v_tables := (
    SELECT table_schema, table_name
    FROM IDENTIFIER(:P_DATABASE || '.INFORMATION_SCHEMA.TABLES')
    WHERE table_type = 'BASE TABLE'
      AND table_schema <> 'INFORMATION_SCHEMA'
      AND table_schema ILIKE :P_SCHEMA_LIKE
      AND table_name   ILIKE :P_TABLE_LIKE
    ORDER BY table_schema, table_name
  );

  LET c CURSOR FOR v_tables;

  FOR rec IN c DO
    v_schema := rec.table_schema;
    v_table  := rec.table_name;

    BEGIN
      -- Build "'KEY~col', value-expression" pairs for OBJECT_CONSTRUCT, one per metric.
      WITH cols AS (
        SELECT ordinal_position, data_type,
               '"' || REPLACE(column_name, '"', '""') || '"' AS q,
               REPLACE(column_name, '''', '''''')           AS k
        FROM IDENTIFIER(:P_DATABASE || '.INFORMATION_SCHEMA.COLUMNS')
        WHERE table_schema = :v_schema AND table_name = :v_table
      )
      SELECT LISTAGG(
               '''NULL_COUNT~' || k || ''', NVL(TO_VARCHAR(COUNT_IF(' || q || ' IS NULL)),''<NULL>'')'
               || CASE
                    WHEN data_type IN ('NUMBER', 'FLOAT') THEN
                         ', ''SUM~' || k || ''', NVL(TO_VARCHAR(SUM(' || q || '::NUMBER(38,4))),''<NULL>'')'
                      || ', ''MIN~' || k || ''', NVL(TO_VARCHAR(MIN(' || q || '::NUMBER(38,4))),''<NULL>'')'
                      || ', ''MAX~' || k || ''', NVL(TO_VARCHAR(MAX(' || q || '::NUMBER(38,4))),''<NULL>'')'
                    WHEN data_type = 'BOOLEAN' THEN
                         ', ''SUM~' || k || ''', NVL(TO_VARCHAR(SUM(IFF(' || q || ', 1, 0))),''<NULL>'')'
                    WHEN data_type = 'TEXT' THEN
                         ', ''SUM_LEN~' || k || ''', NVL(TO_VARCHAR(SUM(LENGTH(RTRIM(' || q || ')))),''<NULL>'')'
                    WHEN data_type = 'DATE' THEN
                         ', ''MIN~' || k || ''', NVL(TO_CHAR(MIN(' || q || '), ''YYYY-MM-DD''),''<NULL>'')'
                      || ', ''MAX~' || k || ''', NVL(TO_CHAR(MAX(' || q || '), ''YYYY-MM-DD''),''<NULL>'')'
                    WHEN data_type = 'TIMESTAMP_NTZ' THEN
                         ', ''MIN~' || k || ''', NVL(TO_CHAR(MIN(' || q || '), ''YYYY-MM-DD HH24:MI:SS''),''<NULL>'')'
                      || ', ''MAX~' || k || ''', NVL(TO_CHAR(MAX(' || q || '), ''YYYY-MM-DD HH24:MI:SS''),''<NULL>'')'
                    ELSE ''   -- TIMESTAMP_TZ/LTZ, TIME, BINARY, VARIANT, GEOGRAPHY: NULL_COUNT only
                  END,
               ', ') WITHIN GROUP (ORDER BY ordinal_position)
      INTO :v_frags
      FROM cols;

      v_sql :=
        'INSERT INTO DWH_MIG.RECON.TARGET_METRICS (RUN_ID, SCHEMA_NAME, TABLE_NAME, COLUMN_NAME, METRIC, METRIC_VALUE) '
        || 'SELECT ''' || REPLACE(:P_RUN_ID, '''', '''''') || ''', '
        ||        '''' || REPLACE(:v_schema, '''', '''''') || ''', '
        ||        '''' || REPLACE(:v_table,  '''', '''''') || ''', '
        ||        'IFF(SPLIT_PART(f.key, ''~'', 1) = ''ROW_COUNT'', ''*'', SUBSTR(f.key, POSITION(''~'' IN f.key) + 1)), '
        ||        'SPLIT_PART(f.key, ''~'', 1), f.value::VARCHAR '
        || 'FROM (SELECT OBJECT_CONSTRUCT(''ROW_COUNT~*'', TO_VARCHAR(COUNT(*)), ' || :v_frags || ') AS o '
        ||       'FROM "' || REPLACE(:P_DATABASE, '"', '""') || '"."' || REPLACE(:v_schema, '"', '""') || '"."' || REPLACE(:v_table, '"', '""') || '") t, '
        || 'LATERAL FLATTEN(INPUT => t.o) f';

      EXECUTE IMMEDIATE :v_sql;
      v_ok := v_ok + 1;
    EXCEPTION
      WHEN OTHER THEN
        v_failed := v_failed + 1;
        INSERT INTO DWH_MIG.RECON.RUN_ERRORS (RUN_ID, SIDE, SCHEMA_NAME, TABLE_NAME, ERROR_MESSAGE)
        VALUES (:P_RUN_ID, 'TARGET', :v_schema, :v_table, :SQLERRM);
    END;
  END FOR;

  RETURN 'run ' || :P_RUN_ID || ': ' || :v_ok || ' tables measured, ' || :v_failed || ' failed (see RUN_ERRORS)';
END;
$$;
