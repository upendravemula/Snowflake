-- 03_insert_customers.sql  (TEST DATA - run on DEV only, never on prod)
-- Initial arrival: three customer snapshots from the source system.

INSERT INTO BRONZE.CUSTOMERS
  (CUSTOMER_ID, CUSTOMER_NAME, CITY, MEMBERSHIP_TIER)
VALUES
  (101, 'Anika Rao', 'Pune', 'Silver'),
  (102, 'Rohan Shah', 'Mumbai', 'Gold'),
  (103, 'Meera Iyer', 'Chennai', 'Silver');
