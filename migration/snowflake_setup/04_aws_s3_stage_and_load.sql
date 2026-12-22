-- 04_aws_s3_stage_and_load.sql  (Snowflake on AWS)
-- Bulk-load path: SQL Server -> Parquet files in S3 -> COPY INTO RAW.
--
-- AWS prerequisites (done once, outside Snowflake):
--   1. S3 bucket in the SAME region as the Snowflake account (avoids cross-region egress),
--      e.g. s3://<company>-dwh-migration/export/
--   2. IAM role with s3:GetObject, s3:GetObjectVersion, s3:ListBucket on that bucket.
--   3. Run step 1 below, then DESC INTEGRATION and put STORAGE_AWS_IAM_USER_ARN and
--      STORAGE_AWS_EXTERNAL_ID into the IAM role's trust policy.
--
-- Export tip: write Parquet (Snappy) files of ~100-250 MB each, ONE FOLDER PER TABLE
-- (export/<schema>/<table>/part-0001.parquet). Parquet keeps types, avoids CSV
-- escaping issues, and loads faster. Tools: ADF / SSIS->S3, AWS DMS, Qlik, Fivetran,
-- or BCP + conversion.

USE ROLE ACCOUNTADMIN;

-- 1) Storage integration (account-level object)
CREATE STORAGE INTEGRATION IF NOT EXISTS S3_DWH_MIGRATION
  TYPE = EXTERNAL_STAGE
  STORAGE_PROVIDER = 'S3'
  ENABLED = TRUE
  STORAGE_AWS_ROLE_ARN = 'arn:aws:iam::<ACCOUNT_ID>:role/<SNOWFLAKE_ACCESS_ROLE>'   -- TODO
  STORAGE_ALLOWED_LOCATIONS = ('s3://<company>-dwh-migration/export/');            -- TODO

DESC INTEGRATION S3_DWH_MIGRATION;   -- copy the two AWS values into the IAM trust policy
GRANT USAGE ON INTEGRATION S3_DWH_MIGRATION TO ROLE SYSADMIN;

USE ROLE SYSADMIN;
USE DATABASE DWH_RAW;
USE SCHEMA DBO;

-- 2) File format + external stage
CREATE FILE FORMAT IF NOT EXISTS DWH_RAW.DBO.FF_PARQUET
  TYPE = PARQUET
  USE_LOGICAL_TYPE = TRUE;

CREATE STAGE IF NOT EXISTS DWH_RAW.DBO.STG_S3_EXPORT
  URL = 's3://<company>-dwh-migration/export/'                                      -- TODO
  STORAGE_INTEGRATION = S3_DWH_MIGRATION
  FILE_FORMAT = DWH_RAW.DBO.FF_PARQUET;

GRANT USAGE ON STAGE DWH_RAW.DBO.STG_S3_EXPORT TO ROLE AR_DWH_RAW_RW;
GRANT USAGE ON FILE FORMAT DWH_RAW.DBO.FF_PARQUET TO ROLE AR_DWH_RAW_RW;

LIST @DWH_RAW.DBO.STG_S3_EXPORT;     -- sanity check: you should see your files

-- 3) Per-table load template. Repeat per table (generate from the inventory CSV).
--    MATCH_BY_COLUMN_NAME maps Parquet columns to table columns by name, so column
--    order does not matter. ON_ERROR = ABORT_STATEMENT: fail loudly, never silently skip.
--
-- COPY INTO DWH_RAW.SALES.ORDERS
-- FROM @DWH_RAW.DBO.STG_S3_EXPORT/sales/orders/
-- FILE_FORMAT = (FORMAT_NAME = 'DWH_RAW.DBO.FF_PARQUET')
-- MATCH_BY_COLUMN_NAME = CASE_INSENSITIVE
-- ON_ERROR = ABORT_STATEMENT
-- PURGE = FALSE;
--
-- COPY INTO is idempotent per file (Snowflake tracks loaded files for 64 days), so a
-- failed run can be safely re-executed without duplicating rows.

-- 4) Load monitoring
-- SELECT * FROM TABLE(INFORMATION_SCHEMA.COPY_HISTORY(
--     TABLE_NAME => 'ORDERS', START_TIME => DATEADD(hour, -24, CURRENT_TIMESTAMP())));
