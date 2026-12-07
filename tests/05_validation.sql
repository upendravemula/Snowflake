-- 05_validation.sql  (read-only checks - safe to run anywhere)
-- Each check RAISES an error when it finds a problem. That error is what makes
-- the CI robot report "failed". Checks that only return rows would never fail CI.

EXECUTE IMMEDIATE $$
DECLARE
    NO_DATA              EXCEPTION (-20001, 'GOLD.DIM_CUSTOMER is empty - the pipeline loaded nothing.');
    BAD_CURRENT_VERSIONS EXCEPTION (-20002, 'Some customer does not have exactly one current version.');
    OVERLAPPING_VERSIONS EXCEPTION (-20003, 'Versions of the same customer overlap in time.');
    ROW_COUNT NUMBER;
BEGIN
    -- Check 1: the dimension has data.
    SELECT COUNT(*) INTO :ROW_COUNT FROM GOLD.DIM_CUSTOMER;
    IF (ROW_COUNT = 0) THEN
        RAISE NO_DATA;
    END IF;

    -- Check 2: every customer has exactly one current version.
    SELECT COUNT(*) INTO :ROW_COUNT FROM (
        SELECT CUSTOMER_ID
        FROM GOLD.DIM_CUSTOMER
        GROUP BY CUSTOMER_ID
        HAVING COUNT_IF(IS_CURRENT) <> 1
    );
    IF (ROW_COUNT > 0) THEN
        RAISE BAD_CURRENT_VERSIONS;
    END IF;

    -- Check 3: no two versions of the same customer overlap.
    SELECT COUNT(*) INTO :ROW_COUNT
    FROM GOLD.DIM_CUSTOMER A
    JOIN GOLD.DIM_CUSTOMER B
      ON A.CUSTOMER_ID = B.CUSTOMER_ID
     AND A.VALID_FROM < B.VALID_FROM
     AND (A.VALID_TO IS NULL OR A.VALID_TO > B.VALID_FROM);
    IF (ROW_COUNT > 0) THEN
        RAISE OVERLAPPING_VERSIONS;
    END IF;

    RETURN 'All validation checks passed';
END;
$$;
