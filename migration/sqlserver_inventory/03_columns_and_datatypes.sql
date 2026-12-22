-- 03_columns_and_datatypes.sql  (SQL Server, read-only)
-- Full column list with a proposed Snowflake type. Export to CSV and review;
-- it also drives the generated DDL and the reconciliation scripts.

SELECT
    s.name  AS schema_name,
    t.name  AS table_name,
    c.column_id,
    c.name  AS column_name,
    ty.name AS sqlserver_type,
    c.max_length, c.precision, c.scale,
    c.is_nullable,
    c.is_identity,
    c.is_computed,
    CASE
        WHEN ty.name IN ('int')                          THEN 'NUMBER(10,0)'
        WHEN ty.name IN ('bigint')                       THEN 'NUMBER(19,0)'
        WHEN ty.name IN ('smallint')                     THEN 'NUMBER(5,0)'
        WHEN ty.name IN ('tinyint')                      THEN 'NUMBER(3,0)'
        WHEN ty.name IN ('bit')                          THEN 'BOOLEAN'
        WHEN ty.name IN ('decimal','numeric')            THEN CONCAT('NUMBER(', c.precision, ',', c.scale, ')')
        WHEN ty.name IN ('money')                        THEN 'NUMBER(19,4)'
        WHEN ty.name IN ('smallmoney')                   THEN 'NUMBER(10,4)'
        WHEN ty.name IN ('float')                        THEN 'FLOAT'
        WHEN ty.name IN ('real')                         THEN 'FLOAT'
        WHEN ty.name IN ('char','varchar')               THEN CONCAT('VARCHAR(', CASE WHEN c.max_length = -1 THEN '16777216' ELSE CAST(c.max_length AS VARCHAR(10)) END, ')')
        WHEN ty.name IN ('nchar','nvarchar')             THEN CONCAT('VARCHAR(', CASE WHEN c.max_length = -1 THEN '16777216' ELSE CAST(c.max_length/2 AS VARCHAR(10)) END, ')')
        WHEN ty.name IN ('text','ntext')                 THEN 'VARCHAR(16777216)'
        WHEN ty.name IN ('date')                         THEN 'DATE'
        WHEN ty.name IN ('time')                         THEN 'TIME'
        WHEN ty.name IN ('datetime','datetime2','smalldatetime') THEN 'TIMESTAMP_NTZ'
        WHEN ty.name IN ('datetimeoffset')               THEN 'TIMESTAMP_TZ'
        WHEN ty.name IN ('uniqueidentifier')             THEN 'VARCHAR(36)'
        WHEN ty.name IN ('binary','varbinary','image','timestamp','rowversion') THEN 'BINARY'
        WHEN ty.name IN ('xml')                          THEN 'VARIANT   -- review'
        WHEN ty.name IN ('geography','geometry')         THEN 'GEOGRAPHY -- review'
        WHEN ty.name IN ('hierarchyid','sql_variant')    THEN 'VARCHAR   -- REVIEW MANUALLY'
        ELSE 'REVIEW MANUALLY'
    END AS suggested_snowflake_type
FROM sys.tables t
JOIN sys.schemas s  ON s.schema_id = t.schema_id
JOIN sys.columns c  ON c.object_id = t.object_id
JOIN sys.types  ty  ON ty.user_type_id = c.user_type_id
WHERE t.is_ms_shipped = 0
ORDER BY s.name, t.name, c.column_id;

-- Columns that need manual attention (types with no clean Snowflake equivalent)
SELECT s.name AS schema_name, t.name AS table_name, c.name AS column_name, ty.name AS sqlserver_type
FROM sys.tables t
JOIN sys.schemas s ON s.schema_id = t.schema_id
JOIN sys.columns c ON c.object_id = t.object_id
JOIN sys.types  ty ON ty.user_type_id = c.user_type_id
WHERE ty.name IN ('xml','geography','geometry','hierarchyid','sql_variant','image','timestamp','rowversion')
   OR c.is_computed = 1;
