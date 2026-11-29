DROP TABLE IF EXISTS transactions_all;

CREATE TABLE transactions_all AS
SELECT DISTINCT
    msno,
    payment_method_id,
    payment_plan_days,
    plan_list_price,
    actual_amount_paid,
    is_auto_renew,
    transaction_date,
    membership_expire_date,
    is_cancel
FROM (
    SELECT * FROM transactions
    UNION ALL
    SELECT * FROM transactions_v2
) AS u;

CREATE INDEX idx_transactions_all_msno_date
    ON transactions_all (msno, transaction_date);

ANALYZE transactions_all;

SELECT
    COUNT(*) AS total_rows,
    COUNT(DISTINCT msno) AS users,
    MIN(transaction_date) AS first_txn,
    MAX(transaction_date) AS last_txn
FROM transactions_all;