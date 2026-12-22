-- 01_recon_tables.sql  (Snowflake)
-- Tables that hold reconciliation metrics from both sides, plus how to load the
-- SQL Server CSV. Run as a role with CREATE TABLE on DWH_MIG.RECON (e.g. DWH_MIGRATION).

USE ROLE DWH_MIGRATION;
USE WAREHOUSE ADHOC_WH;
USE SCHEMA DWH_MIG.RECON;

CREATE TABLE IF NOT EXISTS SOURCE_METRICS (
  RUN_ID        VARCHAR       NOT NULL,   -- label you choose, e.g. '2026-01-pilot-sales'
  SCHEMA_NAME   VARCHAR       NOT NULL,
  TABLE_NAME    VARCHAR       NOT NULL,
  COLUMN_NAME   VARCHAR       NOT NULL,   -- '*' for table-level metrics
  METRIC        VARCHAR       NOT NULL,
  METRIC_VALUE  VARCHAR,
  LOADED_AT     TIMESTAMP_NTZ DEFAULT CURRENT_TIMESTAMP()
);

CREATE TABLE IF NOT EXISTS TARGET_METRICS (
  RUN_ID        VARCHAR       NOT NULL,
  SCHEMA_NAME   VARCHAR       NOT NULL,
  TABLE_NAME    VARCHAR       NOT NULL,
  COLUMN_NAME   VARCHAR       NOT NULL,
  METRIC        VARCHAR       NOT NULL,
  METRIC_VALUE  VARCHAR,
  LOADED_AT     TIMESTAMP_NTZ DEFAULT CURRENT_TIMESTAMP()
);

CREATE TABLE IF NOT EXISTS RUN_ERRORS (
  RUN_ID        VARCHAR,
  SIDE          VARCHAR,                  -- 'TARGET' (source errors come from the SQL Server script)
  SCHEMA_NAME   VARCHAR,
  TABLE_NAME    VARCHAR,
  ERROR_MESSAGE VARCHAR,
  LOGGED_AT     TIMESTAMP_NTZ DEFAULT CURRENT_TIMESTAMP()
);

CREATE STAGE IF NOT EXISTS STG_RECON
  FILE_FORMAT = (TYPE = CSV SKIP_HEADER = 1 FIELD_OPTIONALLY_ENCLOSED_BY = '"' NULL_IF = ('NULL', ''));

-- ---------- Load the SQL Server CSV ----------
-- 1) Upload the file (from your machine, using SnowSQL or Snowflake CLI):
--      PUT file://C:/path/to/source_metrics.csv @DWH_MIG.RECON.STG_RECON AUTO_COMPRESS = TRUE;
--    (or: snow stage copy C:\path\source_metrics.csv @DWH_MIG.RECON.STG_RECON)
--
-- 2) Load it, tagging it with a run id (use the SAME run id for the target procedure):
--
-- COPY INTO SOURCE_METRICS (RUN_ID, SCHEMA_NAME, TABLE_NAME, COLUMN_NAME, METRIC, METRIC_VALUE)
-- FROM (
--   SELECT '2026-01-pilot-sales', $1, $2, $3, $4, $5
--   FROM @DWH_MIG.RECON.STG_RECON/source_metrics.csv.gz
-- )
-- ON_ERROR = ABORT_STATEMENT;
--
-- To re-run a run id, first: DELETE FROM SOURCE_METRICS WHERE RUN_ID = '<id>';
