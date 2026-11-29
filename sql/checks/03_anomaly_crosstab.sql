-- 1) 이상 행 교차 확인 (transactions)
SELECT
    COUNT(*) FILTER (WHERE is_cancel = 1 AND payment_plan_days = 0) AS cancel_and_zero_days,
    COUNT(*) FILTER (WHERE is_cancel = 0 AND payment_plan_days = 0) AS zero_days_not_cancel,
    COUNT(*) FILTER (WHERE membership_expire_date < transaction_date AND is_cancel = 1) AS expire_before_and_cancel,
    COUNT(*) FILTER (WHERE actual_amount_paid = 0 AND payment_plan_days > 0) AS free_with_plan
FROM transactions;

-- 2) transactions_v2의 과거 거래가 기존 거래와 같은 사용자·같은 날인지
SELECT
    COUNT(*) AS v2_old_rows,
    COUNT(*) FILTER (
        WHERE EXISTS (
            SELECT 1
            FROM transactions AS t
            WHERE t.msno = v.msno
              AND t.transaction_date = v.transaction_date
        )
    ) AS same_user_same_day
FROM transactions_v2 AS v
WHERE v.transaction_date < DATE '2017-03-01';