-- 04_row_level_hash_template.sql  (TEMPLATE - both engines)
-- Use when the aggregate metrics (01-03) show a MISMATCH, or for critical tables
-- (finance, billing) where aggregates are not enough.
-- Strategy: bucket rows by primary key range, hash every row, sum the hashes per bucket,
-- then compare buckets. Drill into only the bad buckets (narrow the range, repeat).
--
-- Worked example for a table  sales.orders(order_id BIGINT PK, customer_id INT,
-- order_date DATETIME2, amount DECIMAL(18,2), status VARCHAR(20)).
-- Replace the table, the key, the bucket size, and the column list for your table.
--
-- NORMALISATION RULES (both sides MUST produce the identical string per row):
--   * NULL           -> '<NULL>'
--   * numbers        -> plain CAST to VARCHAR  (keep the same scale on both sides)
--   * datetimes      -> 'YYYY-MM-DD HH24:MI:SS' (fractions dropped)
--   * strings        -> as-is, RTRIM'd. Non-ASCII text: SQL Server HASHBYTES over VARCHAR
--                       uses the column code page, Snowflake MD5 uses UTF-8, so non-ASCII
--                       characters can hash differently. Verify on a small table first.
--   * bit/BOOLEAN    -> convert both to 0/1.
-- !! Verify this template on a SMALL table (both sides agree) before trusting it on big ones.

-- ===================== SQL Server =====================
SELECT
    order_id / 1000000 AS bucket,                           -- 1M keys per bucket
    COUNT_BIG(*)       AS row_cnt,
    SUM(CAST(CONVERT(BIGINT, 0x00 + SUBSTRING(HASHBYTES('MD5', CONCAT_WS('|',
          ISNULL(CAST(order_id    AS VARCHAR(40)), '<NULL>'),
          ISNULL(CAST(customer_id AS VARCHAR(40)), '<NULL>'),
          ISNULL(CONVERT(VARCHAR(19), order_date, 120), '<NULL>'),
          ISNULL(CAST(amount      AS VARCHAR(40)), '<NULL>'),
          ISNULL(RTRIM(status), '<NULL>')
        )), 1, 7)) AS DECIMAL(38,0))) AS hash_sum           -- first 7 bytes of MD5 -> positive BIGINT
FROM sales.orders WITH (NOLOCK)
GROUP BY order_id / 1000000
ORDER BY bucket;

-- ===================== Snowflake =====================
SELECT
    FLOOR(order_id / 1000000)  AS bucket,
    COUNT(*)                   AS row_cnt,
    SUM(TO_NUMBER(SUBSTR(MD5(CONCAT_WS('|',
          NVL(TO_VARCHAR(order_id),    '<NULL>'),
          NVL(TO_VARCHAR(customer_id), '<NULL>'),
          NVL(TO_CHAR(order_date, 'YYYY-MM-DD HH24:MI:SS'), '<NULL>'),
          NVL(TO_VARCHAR(amount),      '<NULL>'),
          NVL(RTRIM(status),           '<NULL>')
        )), 1, 14), 'XXXXXXXXXXXXXX'))  AS hash_sum         -- first 14 hex chars = 7 bytes
FROM DWH_CORE.SALES.ORDERS
GROUP BY FLOOR(order_id / 1000000)
ORDER BY bucket;

-- Compare: load the SQL Server bucket output into DWH_MIG.RECON (e.g. a table
-- ROW_HASH_SOURCE(table_name, bucket, row_cnt, hash_sum)), then:
--
-- SELECT s.bucket, s.row_cnt AS src_rows, t.row_cnt AS tgt_rows, s.hash_sum AS src_hash, t.hash_sum AS tgt_hash
-- FROM ROW_HASH_SOURCE s
-- FULL OUTER JOIN (<snowflake query above>) t ON t.bucket = s.bucket
-- WHERE s.table_name = 'sales.orders'
--   AND (s.row_cnt IS DISTINCT FROM t.row_cnt OR s.hash_sum IS DISTINCT FROM t.hash_sum);
