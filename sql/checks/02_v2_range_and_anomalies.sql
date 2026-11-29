-- 1) transactions_v2의 월별 거래 수
SELECT
    CAST(DATE_TRUNC('month', transaction_date) AS DATE) AS txn_month,
    COUNT(*) AS n_rows
FROM transactions_v2
GROUP BY 1
ORDER BY 1;

-- 2) transactions_v2 사용자가 transactions에도 있는지
SELECT
    COUNT(DISTINCT v.msno) AS v2_users,
    COUNT(DISTINCT v.msno) FILTER (
        WHERE EXISTS (SELECT 1 FROM transactions AS t WHERE t.msno = v.msno)
    ) AS also_in_transactions
FROM transactions_v2 AS v;

-- 3) transactions 이상치 점검
SELECT
    COUNT(*) FILTER (WHERE membership_expire_date < transaction_date) AS expire_before_txn,
    COUNT(*) FILTER (WHERE is_cancel = 1) AS cancel_rows,
    COUNT(*) FILTER (WHERE payment_plan_days = 0) AS zero_plan_days,
    COUNT(*) FILTER (WHERE actual_amount_paid = 0) AS zero_amount
FROM transactions;