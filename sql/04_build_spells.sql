DROP TABLE IF EXISTS sub_spells_labeled;
DROP TABLE IF EXISTS sub_spells;
DROP TABLE IF EXISTS sub_events;

-- 1) 취소 행 제외, 직전까지의 최대 만료일 계산
CREATE TABLE sub_events AS
SELECT
    msno,
    transaction_date,
    membership_expire_date,
    actual_amount_paid,
    MAX(membership_expire_date) OVER (
        PARTITION BY msno
        ORDER BY transaction_date, membership_expire_date
        ROWS BETWEEN UNBOUNDED PRECEDING AND 1 PRECEDING
    ) AS prev_max_expire
FROM transactions_all
WHERE is_cancel = 0;

-- 2) 직전 만료일 + 30일을 넘긴 거래부터 새 구간
CREATE TABLE sub_spells AS
WITH flagged AS (
    SELECT
        msno,
        transaction_date,
        membership_expire_date,
        actual_amount_paid,
        CASE
            WHEN prev_max_expire IS NULL THEN 1
            WHEN transaction_date > prev_max_expire + 30 THEN 1
            ELSE 0
        END AS is_new_spell
    FROM sub_events
),
numbered AS (
    SELECT
        *,
        SUM(is_new_spell) OVER (
            PARTITION BY msno
            ORDER BY transaction_date, membership_expire_date
            ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
        ) AS spell_no
    FROM flagged
)
SELECT
    msno,
    spell_no,
    MIN(transaction_date) AS spell_start,
    MAX(membership_expire_date) AS spell_end,
    COUNT(*) AS n_txns,
    SUM(actual_amount_paid) AS total_paid
FROM numbered
GROUP BY msno, spell_no;

-- 3) 구간 상태 라벨링
CREATE TABLE sub_spells_labeled AS
WITH nxt AS (
    SELECT
        *,
        LEAD(spell_start) OVER (PARTITION BY msno ORDER BY spell_no) AS next_spell_start
    FROM sub_spells
)
SELECT
    *,
    CASE
        WHEN next_spell_start IS NOT NULL THEN 'churned_returned'
        WHEN spell_end + 30 <= DATE '2017-03-31' THEN 'churned_gone'
        ELSE 'censored'
    END AS churn_status
FROM nxt;

CREATE INDEX idx_spells_msno ON sub_spells_labeled (msno);
ANALYZE sub_spells_labeled;