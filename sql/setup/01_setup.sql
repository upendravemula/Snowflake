-- 01_setup.sql
-- Creates the schemas, warehouse, tables and stream. Safe to re-run:
-- every statement is IF NOT EXISTS, so existing data is never wiped.
--
-- The database is NOT named here on purpose. CI/CD connects to the right
-- database (CUSTOMER_ANALYTICS_DB_DEV or CUSTOMER_ANALYTICS_DB).
-- When running by hand in a Snowflake worksheet, select the database first.

CREATE SCHEMA IF NOT EXISTS BRONZE;
CREATE SCHEMA IF NOT EXISTS GOLD;

-- The warehouse WH_CUSTOMER_ETL is account-level infrastructure, created once by
-- an administrator, so it is not part of this deployment. The CI/CD roles only
-- have USAGE on it (they cannot create warehouses).

CREATE TABLE IF NOT EXISTS BRONZE.CUSTOMERS (
  SOURCE_REC_ID    NUMBER IDENTITY START 1 INCREMENT 1,
  CUSTOMER_ID      NUMBER NOT NULL,
  CUSTOMER_NAME    VARCHAR(100),
  CITY             VARCHAR(100),
  MEMBERSHIP_TIER  VARCHAR(50),
  SOURCE_UPDATED_AT TIMESTAMP_NTZ DEFAULT CURRENT_TIMESTAMP()
);

CREATE TABLE IF NOT EXISTS GOLD.DIM_CUSTOMER (
  CUSTOMER_ID      NUMBER NOT NULL,
  CUSTOMER_NAME    VARCHAR(100),
  CITY             VARCHAR(100),
  MEMBERSHIP_TIER  VARCHAR(50),
  VALID_FROM       TIMESTAMP_NTZ NOT NULL,
  VALID_TO         TIMESTAMP_NTZ,
  IS_CURRENT       BOOLEAN NOT NULL
);

CREATE STREAM IF NOT EXISTS BRONZE.CUSTOMER_STREAM
  ON TABLE BRONZE.CUSTOMERS
  APPEND_ONLY = TRUE;
