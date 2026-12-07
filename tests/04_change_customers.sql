-- 04_change_customers.sql  (TEST DATA - run on DEV only, never on prod)
-- The next source snapshots contain a city change, an unchanged customer,
-- and a newly registered customer.

INSERT INTO BRONZE.CUSTOMERS
  (CUSTOMER_ID, CUSTOMER_NAME, CITY, MEMBERSHIP_TIER)
VALUES
  (101, 'Anika Rao', 'Bengaluru', 'Silver'), -- city change: expire old row, insert new
  (102, 'Rohan Shah', 'Mumbai', 'Gold'),     -- unchanged
  (104, 'Sara Khan', 'Delhi', 'Bronze');     -- new customer

-- A later membership upgrade, as a separate load so both versions are visible.
INSERT INTO BRONZE.CUSTOMERS
  (CUSTOMER_ID, CUSTOMER_NAME, CITY, MEMBERSHIP_TIER)
VALUES (101, 'Anika Rao', 'Bengaluru', 'Gold'); -- membership change
