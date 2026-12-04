select * from CUSTOMER_ANALYTICS_DB.BRONZE.CUSTOMER_STREAM;
select * from CUSTOMER_ANALYTICS_DB.GOLD.DIM_CUSTOMER;

SELECT
            src.CUSTOMER_ID AS MERGE_KEY,
            src.CUSTOMER_ID,
            src.CUSTOMER_NAME,
            src.CITY,
            src.MEMBERSHIP_TIER
        FROM  customer_analytics_db.bronze.customer_stream  src
        JOIN customer_analytics_db.GOLD.DIM_CUSTOMER tgt
          ON src.CUSTOMER_ID = tgt.CUSTOMER_ID
         AND tgt.IS_CURRENT = TRUE
        WHERE
               tgt.CUSTOMER_NAME IS DISTINCT FROM src.CUSTOMER_NAME
           -- OR tgt.CITY IS DISTINCT FROM src.CITY
            OR tgt.MEMBERSHIP_TIER IS DISTINCT FROM src.MEMBERSHIP_TIER ;
union all

 SELECT
            NULL AS MERGE_KEY,
            src.CUSTOMER_ID,
            src.CUSTOMER_NAME,
            src.CITY,
            src.MEMBERSHIP_TIER
        FROM customer_analytics_db.bronze.customer_stream src
        LEFT JOIN customer_analytics_db.GOLD.DIM_CUSTOMER tgt
          ON src.CUSTOMER_ID = tgt.CUSTOMER_ID
         AND tgt.IS_CURRENT = TRUE
        WHERE
               tgt.CUSTOMER_ID IS NULL
            OR
            tgt.CUSTOMER_NAME IS DISTINCT FROM src.CUSTOMER_NAME
            OR tgt.CITY IS DISTINCT FROM src.CITY
            OR tgt.MEMBERSHIP_TIER IS DISTINCT FROM src.MEMBERSHIP_TIER;
            