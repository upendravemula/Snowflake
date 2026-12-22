-- 01_source_metrics.sql  (SQL Server 2017+, read-only)
-- Computes reconciliation metrics per table/column on the SOURCE. One table scan per table.
--
-- Metrics (kept identical to the Snowflake procedure SP_COMPUTE_TARGET_METRICS):
--   ROW_COUNT   (column '*')   every table
--   NULL_COUNT                 every column
--   SUM / MIN / MAX            numeric columns (as DECIMAL(38,4)); SUM only for bit
--   MIN / MAX                  date ('YYYY-MM-DD') and datetime/datetime2/smalldatetime
--                              ('YYYY-MM-DD HH24:MI:SS', fractions ignored)
--   SUM_LEN                    char/varchar/nchar/nvarchar/uniqueidentifier (sum of LEN)
--   datetimeoffset, time, xml, binary, geography etc.: NULL_COUNT only.
--
-- !! Running this against a 50 TB source is heavy. Run it:
--    * off-hours, or against a read replica / restored copy / snapshot,
--    * per schema or per table at first (@SchemaFilter / @TableFilter),
--    * with @RowCountOnly = 1 for a fast first pass over the biggest tables.
--    The source must be FROZEN (or you must compare against the same cut-off point) or
--    counts will legitimately differ from the target.
--
-- Output: result set 1 = metrics, result set 2 = tables that failed. Save result set 1
-- as CSV (SSMS: right-click grid > Save Results As) and load it with
-- reconciliation/snowflake/01_recon_tables.sql.

SET NOCOUNT ON;

DECLARE @SchemaFilter SYSNAME = NULL;   -- e.g. N'sales'; NULL = all schemas
DECLARE @TableFilter  SYSNAME = NULL;   -- e.g. N'orders'; NULL = all tables
DECLARE @RowCountOnly BIT     = 0;      -- 1 = only ROW_COUNT (fast)

IF OBJECT_ID('tempdb..#metrics') IS NOT NULL DROP TABLE #metrics;
IF OBJECT_ID('tempdb..#errors')  IS NOT NULL DROP TABLE #errors;

CREATE TABLE #metrics (
    schema_name  SYSNAME      NOT NULL,
    table_name   SYSNAME      NOT NULL,
    column_name  NVARCHAR(256) NOT NULL,
    metric       VARCHAR(30)  NOT NULL,
    metric_value VARCHAR(100) NULL
);
CREATE TABLE #errors (schema_name SYSNAME, table_name SYSNAME, error_message NVARCHAR(4000));

DECLARE @s SYSNAME, @t SYSNAME, @obj INT;
DECLARE @agg NVARCHAR(MAX), @vals NVARCHAR(MAX), @sql NVARCHAR(MAX), @n INT, @msg NVARCHAR(400);

DECLARE tcur CURSOR LOCAL FAST_FORWARD FOR
    SELECT s.name, t.name, t.object_id
    FROM sys.tables t
    JOIN sys.schemas s ON s.schema_id = t.schema_id
    WHERE t.is_ms_shipped = 0
      AND (@SchemaFilter IS NULL OR s.name = @SchemaFilter)
      AND (@TableFilter  IS NULL OR t.name = @TableFilter)
    ORDER BY s.name, t.name;

OPEN tcur;
FETCH NEXT FROM tcur INTO @s, @t, @obj;

WHILE @@FETCH_STATUS = 0
BEGIN
    BEGIN TRY
        SELECT @agg = NULL, @vals = NULL, @n = 0;

        ;WITH cols AS (
            SELECT c.column_id,
                   QUOTENAME(c.name)                 AS q,
                   REPLACE(c.name, '''', '''''')     AS k,
                   CASE
                     WHEN ty.name IN ('tinyint','smallint','int','bigint','decimal','numeric','money','smallmoney','float','real') THEN 'N'
                     WHEN ty.name = 'bit'              THEN 'B'
                     WHEN ty.name IN ('char','varchar','nchar','nvarchar') THEN 'S'
                     WHEN ty.name = 'uniqueidentifier' THEN 'G'
                     WHEN ty.name = 'date'             THEN 'T'
                     WHEN ty.name IN ('datetime','datetime2','smalldatetime') THEN 'D'
                     ELSE 'O'
                   END AS cls
            FROM sys.columns c
            JOIN sys.types ty ON ty.user_type_id = c.system_type_id   -- resolves alias types to base type
            WHERE c.object_id = @obj
        ),
        m AS (
            SELECT c.column_id, c.k, v.metric, v.suffix, v.agg
            FROM cols c
            CROSS APPLY (VALUES
                ('NULL_COUNT', 'nc',
                    'CAST(SUM(CAST(CASE WHEN ' + c.q + ' IS NULL THEN 1 ELSE 0 END AS BIGINT)) AS VARCHAR(100))'),
                ('SUM', 'sm',
                    CASE WHEN c.cls = 'N' THEN 'CAST(SUM(CAST(' + c.q + ' AS DECIMAL(38,4))) AS VARCHAR(100))'
                         WHEN c.cls = 'B' THEN 'CAST(SUM(CAST(' + c.q + ' AS BIGINT)) AS VARCHAR(100))' END),
                ('MIN', 'mn',
                    CASE WHEN c.cls = 'N' THEN 'CAST(MIN(CAST(' + c.q + ' AS DECIMAL(38,4))) AS VARCHAR(100))'
                         WHEN c.cls = 'T' THEN 'CONVERT(VARCHAR(10), MIN(' + c.q + '), 23)'
                         WHEN c.cls = 'D' THEN 'CONVERT(VARCHAR(19), MIN(' + c.q + '), 120)' END),
                ('MAX', 'mx',
                    CASE WHEN c.cls = 'N' THEN 'CAST(MAX(CAST(' + c.q + ' AS DECIMAL(38,4))) AS VARCHAR(100))'
                         WHEN c.cls = 'T' THEN 'CONVERT(VARCHAR(10), MAX(' + c.q + '), 23)'
                         WHEN c.cls = 'D' THEN 'CONVERT(VARCHAR(19), MAX(' + c.q + '), 120)' END),
                ('SUM_LEN', 'sl',
                    CASE WHEN c.cls = 'S' THEN 'CAST(SUM(CAST(LEN(' + c.q + ') AS BIGINT)) AS VARCHAR(100))'
                         WHEN c.cls = 'G' THEN 'CAST(SUM(CAST(LEN(CAST(' + c.q + ' AS VARCHAR(36))) AS BIGINT)) AS VARCHAR(100))' END)
            ) v(metric, suffix, agg)
            WHERE v.agg IS NOT NULL
              AND (@RowCountOnly = 0)
        )
        SELECT
            @agg  = STRING_AGG(CAST(m.agg + ' AS m' + CAST(m.column_id AS VARCHAR(10)) + '_' + m.suffix AS NVARCHAR(MAX)), ', '),
            @vals = STRING_AGG(CAST('(N''' + m.k + ''',''' + m.metric + ''',ISNULL(a.m'
                                    + CAST(m.column_id AS VARCHAR(10)) + '_' + m.suffix + ',''<NULL>''))' AS NVARCHAR(MAX)), ', '),
            @n    = COUNT(*)
        FROM m;

        IF @n >= 1000
            THROW 50001, 'Too many metrics for one VALUES list (>=1000). Split this wide table.', 1;

        SET @sql =
              N'INSERT #metrics (schema_name, table_name, column_name, metric, metric_value) '
            + N'SELECT N''' + REPLACE(@s, '''', '''''') + N''', N''' + REPLACE(@t, '''', '''''') + N''', v.c, v.m, v.val '
            + N'FROM (SELECT CAST(COUNT_BIG(*) AS VARCHAR(100)) AS rc' + ISNULL(N', ' + @agg, N'')
            + N' FROM ' + QUOTENAME(@s) + N'.' + QUOTENAME(@t) + N' WITH (NOLOCK)) a '
            + N'CROSS APPLY (VALUES (N''*'',''ROW_COUNT'',a.rc)' + ISNULL(N', ' + @vals, N'') + N') v(c, m, val);';

        EXEC sys.sp_executesql @sql;

        SET @msg = CONVERT(VARCHAR(19), GETDATE(), 120) + ' done ' + @s + '.' + @t;
        RAISERROR('%s', 0, 1, @msg) WITH NOWAIT;
    END TRY
    BEGIN CATCH
        INSERT #errors VALUES (@s, @t, ERROR_MESSAGE());
        SET @msg = 'FAILED ' + @s + '.' + @t + ': ' + LEFT(ERROR_MESSAGE(), 200);
        RAISERROR('%s', 0, 1, @msg) WITH NOWAIT;
    END CATCH;

    FETCH NEXT FROM tcur INTO @s, @t, @obj;
END

CLOSE tcur; DEALLOCATE tcur;

-- Result set 1: metrics (export this as CSV, header row included)
SELECT schema_name, table_name, column_name, metric, metric_value
FROM #metrics
ORDER BY schema_name, table_name, column_name, metric;

-- Result set 2: tables that could not be measured (fix and re-run just those)
SELECT * FROM #errors ORDER BY schema_name, table_name;
