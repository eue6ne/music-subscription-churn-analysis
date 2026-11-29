-- 1) 구간 상태 분포
SELECT
    churn_status,
    COUNT(*) AS n_spells,
    COUNT(DISTINCT msno) AS n_users
FROM sub_spells_labeled
GROUP BY churn_status
ORDER BY n_spells DESC;

-- 2) 사용자당 구간 수 분포
SELECT
    n_spells,
    COUNT(*) AS n_users
FROM (
    SELECT msno, COUNT(*) AS n_spells
    FROM sub_spells
    GROUP BY msno
) AS u
GROUP BY n_spells
ORDER BY n_spells;

-- 3) train_v2 사용자의 마지막 만료일 월 분포
SELECT
    CAST(DATE_TRUNC('month', last_expire) AS DATE) AS expire_month,
    COUNT(*) AS n_users
FROM (
    SELECT tr.msno, MAX(t.membership_expire_date) AS last_expire
    FROM train_v2 AS tr
    JOIN transactions_all AS t ON t.msno = tr.msno
    GROUP BY tr.msno
) AS x
GROUP BY 1
ORDER BY 1 DESC
LIMIT 8;
-- 참고: 이 쿼리는 내림차순 상위 8개만 봐서 이상치 꼬리만 보여줍니다. 06_expiry_and_label_month.sql의 2번이 이를 대체합니다.