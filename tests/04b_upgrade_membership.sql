-- 04b_upgrade_membership.sql  (TEST DATA - run on DEV only, never on prod)
-- A later membership upgrade. It is its own file because the pipeline keeps only
-- the latest row per customer within one load; running it as a separate load
-- makes both the city change and the upgrade visible as separate versions.

INSERT INTO BRONZE.CUSTOMERS
  (CUSTOMER_ID, CUSTOMER_NAME, CITY, MEMBERSHIP_TIER)
VALUES (101, 'Anika Rao', 'Bengaluru', 'Gold'); -- membership change
