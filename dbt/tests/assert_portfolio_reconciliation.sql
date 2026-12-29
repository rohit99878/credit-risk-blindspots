-- A singular dbt test returns rows only when a check fails.
WITH raw AS (
    SELECT * FROM {{ source('public', 'loans_raw') }}
), mart AS (
    SELECT * FROM {{ ref('mart_credit_risk') }}
), raw_totals AS (
    SELECT COUNT(*) AS loans, COUNT(is_default) AS known,
           SUM(is_default) AS defaults, SUM(loan_amnt) AS exposure,
           SUM(loan_amnt) FILTER (WHERE is_default IS NOT NULL) AS eligible,
           SUM(loan_amnt) FILTER (WHERE is_default = 1) AS defaulted
    FROM raw
), mart_totals AS (
    SELECT COUNT(*) AS loans, COUNT(is_default) AS known,
           SUM(is_default) AS defaults, SUM(loan_amount) AS exposure,
           SUM(loan_amount) FILTER (WHERE is_default IS NOT NULL) AS eligible,
           SUM(defaulted_loan_amount) AS defaulted
    FROM mart
), mismatches AS (
    SELECT COUNT(*) AS failures
    FROM raw r FULL JOIN mart m USING (id)
    WHERE r.id IS NULL OR m.id IS NULL
       OR m.is_default IS DISTINCT FROM r.is_default
       OR m.quality_label IS DISTINCT FROM r.quality_label
       OR m.total_issues IS DISTINCT FROM r.total_issues
       OR m.debt_to_income IS DISTINCT FROM CASE WHEN r.dti >= 0 THEN r.dti END
       OR m.annual_income IS DISTINCT FROM r.annual_inc
       OR m.revolving_utilization IS DISTINCT FROM r.revol_util
       OR m.open_accounts IS DISTINCT FROM r.open_acc
       OR m.public_records IS DISTINCT FROM r.pub_rec
       OR m.mortgage_accounts IS DISTINCT FROM r.mort_acc
       OR m.bankruptcies IS DISTINCT FROM r.pub_rec_bankruptcies
       OR m.delinquencies_2yr IS DISTINCT FROM r.delinq_2yrs
       OR m.total_accounts IS DISTINCT FROM r.total_acc
       OR m.revolving_balance IS DISTINCT FROM r.revol_bal
       OR (m.debt_to_income IS NULL) IS DISTINCT FROM (m.dti_category = 'Unknown')
       OR m.default_with_quality_flags IS DISTINCT FROM CASE
           WHEN r.is_default IS NULL THEN NULL
           WHEN r.is_default = 1 AND r.total_issues > 0 THEN 1 ELSE 0 END
)
SELECT 'portfolio_totals' AS failed_check
FROM raw_totals r CROSS JOIN mart_totals m
WHERE ROW(r.loans,r.known,r.defaults,r.exposure,r.eligible,r.defaulted)
      IS DISTINCT FROM ROW(m.loans,m.known,m.defaults,m.exposure,m.eligible,m.defaulted)
UNION ALL
SELECT 'row_level_integrity' FROM mismatches WHERE failures > 0
