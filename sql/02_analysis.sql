-- Credit Risk Blind Spots | Rohit Mendhekar
-- Run in credit_risk_db_v2. Read-only queries.
-- Default rates use known outcomes only. Exposure is original loan amount,
-- not outstanding balance or realized loss. Thresholds are analyst-defined.

-- QUERY 1: Employment length and grade (NULL handling + GROUP BY)
SELECT COALESCE(emp_length, 'Not Provided') AS employment_length,
       grade, COUNT(*) AS known_outcomes, SUM(is_default) AS total_defaults,
       ROUND(AVG(is_default)*100,2) AS default_rate,
       ROUND(AVG(loan_amnt),2) AS avg_loan_amount
FROM loans_raw WHERE is_default IS NOT NULL
GROUP BY COALESCE(emp_length, 'Not Provided'), grade
HAVING COUNT(*) > 50
ORDER BY default_rate DESC, known_outcomes DESC, employment_length, grade;

-- QUERY 2: States above portfolio benchmarks (CTE + CROSS JOIN)
-- Compare unrounded, loan-weighted metrics among known outcomes.
WITH state_quality AS (
    SELECT addr_state, COUNT(*) AS known_outcomes,
           AVG(total_issues) AS avg_quality_issues,
           SUM(flag_null_any) AS total_null_flags,
           AVG(is_default)*100 AS default_rate,
           SUM(loan_amnt) AS eligible_exposure
    FROM loans_raw WHERE is_default IS NOT NULL GROUP BY addr_state
    HAVING COUNT(*) > 30
), national_avg AS (
    SELECT AVG(is_default)*100 AS national_default_rate,
           AVG(total_issues) AS national_avg_issues
    FROM loans_raw WHERE is_default IS NOT NULL
)
SELECT s.addr_state, s.known_outcomes,
       ROUND(s.avg_quality_issues,4) AS avg_quality_issues,
       ROUND(n.national_avg_issues,4) AS national_avg_issues,
       s.total_null_flags, ROUND(s.default_rate,2) AS default_rate,
       ROUND(n.national_default_rate,2) AS national_default_rate,
       ROUND(s.default_rate-n.national_default_rate,2) AS deviation_pp,
       s.eligible_exposure
FROM state_quality s CROSS JOIN national_avg n
WHERE s.default_rate > n.national_default_rate
  AND s.avg_quality_issues > n.national_avg_issues
ORDER BY deviation_pp DESC, s.addr_state;

-- QUERY 3: Regional quality cohorts above portfolio default rate (JOIN + subquery)
SELECT s.region, s.region_group, l.quality_label,
       COUNT(*) AS known_outcomes, SUM(l.is_default) AS total_defaults,
       ROUND(AVG(l.is_default)*100,2) AS default_rate,
       SUM(l.loan_amnt) AS eligible_exposure,
       ROUND(AVG(l.loan_amnt),2) AS avg_loan_amount,
       ROUND(AVG(l.total_issues),4) AS avg_quality_issues
FROM loans_raw l JOIN state_region s ON l.addr_state=s.addr_state
WHERE l.is_default IS NOT NULL
GROUP BY s.region,s.region_group,l.quality_label
HAVING AVG(l.is_default) > (SELECT AVG(is_default) FROM loans_raw WHERE is_default IS NOT NULL)
ORDER BY default_rate DESC, known_outcomes DESC, s.region, l.quality_label;

-- QUERY 4: Grade ranking within quality cohorts (RANK + cumulative exposure)
-- Cumulative exposure covers displayed cohorts only (>30 known outcomes).
SELECT quality_label, grade, COUNT(*) AS known_outcomes,
       ROUND(AVG(is_default)*100,2) AS default_rate,
       SUM(loan_amnt) AS eligible_exposure,
       RANK() OVER (PARTITION BY quality_label ORDER BY AVG(is_default) DESC) AS risk_rank,
       SUM(SUM(loan_amnt)) OVER (PARTITION BY quality_label ORDER BY AVG(is_default) DESC, grade ROWS UNBOUNDED PRECEDING) AS cumulative_exposure,
       ROUND(AVG(int_rate),2) AS avg_interest_rate,
       ROUND(AVG(CASE WHEN dti >= 0 THEN dti END),2) AS avg_dti
FROM loans_raw WHERE is_default IS NOT NULL
GROUP BY quality_label,grade HAVING COUNT(*) > 30
ORDER BY quality_label,risk_rank,grade;

-- QUERY 5: Observed rates versus assumed grade benchmarks (JOIN + NTILE)
-- Assumed rates are not official Lending Club rates. Signed exposure proxy
-- is distinct from the same-year CLEAN benchmark and is not actual loss.
SELECT g.grade,g.risk_category,g.assumed_default_rate,l.quality_label,
       COUNT(*) AS known_outcomes,
       ROUND(AVG(l.is_default)*100,2) AS actual_rate,
       ROUND(AVG(l.is_default)*100-g.assumed_default_rate,2) AS variance_pp,
       SUM(l.loan_amnt) AS eligible_exposure,
       ROUND(SUM(l.loan_amnt)*(AVG(l.is_default)-g.assumed_default_rate/100),2) AS estimated_excess_exposure_vs_assumed,
       NTILE(4) OVER (ORDER BY AVG(l.is_default)*100-g.assumed_default_rate DESC,g.grade,l.quality_label) AS risk_quartile
FROM loans_raw l JOIN grade_risk_profile g ON l.grade=g.grade
WHERE l.is_default IS NOT NULL
GROUP BY g.grade,g.risk_category,g.assumed_default_rate,l.quality_label
HAVING COUNT(*) > 30
ORDER BY variance_pp DESC,g.grade,l.quality_label;

-- QUERY 6: Loan purpose and quality (CASE + GROUP BY)
-- Risk bands are descriptive analyst-defined thresholds, not predictions.
SELECT purpose,quality_label,COUNT(*) AS known_outcomes,
       ROUND(AVG(is_default)*100,2) AS default_rate,
       SUM(loan_amnt) AS eligible_exposure,
       CASE WHEN AVG(is_default)*100 >= 20 THEN 'HIGH RISK'
            WHEN AVG(is_default)*100 >= 13 THEN 'MEDIUM RISK'
            ELSE 'LOW RISK' END AS risk_category,
       ROUND(AVG(int_rate),2) AS avg_interest_rate
FROM loans_raw WHERE is_default IS NOT NULL
GROUP BY purpose,quality_label HAVING COUNT(*) > 30
ORDER BY default_rate DESC,purpose,quality_label;

-- QUERY 7: Origination-year trends and same-year CLEAN benchmark
-- LAG compares adjacent available cohorts; only report YoY for consecutive years.
-- Exposure proxy applies count-based rate gap to eligible original loan amount.
WITH yearly AS (
    SELECT issue_year,quality_label,COUNT(*) AS total_loans,
           COUNT(is_default) AS known_outcomes,
           SUM(is_default) AS default_loans,
           AVG(is_default)*100 AS default_rate,
           COALESCE(SUM(loan_amnt) FILTER (WHERE is_default IS NOT NULL),0) AS eligible_exposure
    FROM loans_raw GROUP BY issue_year,quality_label
), trends AS (
    SELECT y.*, c.default_rate AS clean_rate,
           LAG(y.default_rate) OVER (PARTITION BY y.quality_label ORDER BY y.issue_year) AS prior_rate,
           LAG(y.issue_year) OVER (PARTITION BY y.quality_label ORDER BY y.issue_year) AS prior_year,
           SUM(y.total_loans) OVER (PARTITION BY y.quality_label ORDER BY y.issue_year ROWS UNBOUNDED PRECEDING) AS running_total
    FROM yearly y LEFT JOIN yearly c ON y.issue_year=c.issue_year AND c.quality_label='CLEAN'
)
SELECT issue_year,quality_label,total_loans,known_outcomes,
       total_loans-known_outcomes AS unknown_outcomes,default_loans,
       ROUND(100.0*known_outcomes/NULLIF(total_loans,0),2) AS outcome_coverage,
       ROUND(default_rate,2) AS default_rate,
       CASE WHEN issue_year=prior_year+1 THEN ROUND(default_rate-prior_rate,2) END AS yoy_change_pp,
       running_total,eligible_exposure,ROUND(clean_rate,2) AS same_year_clean_rate,
       ROUND(default_rate-clean_rate,2) AS gap_pp,
       ROUND(eligible_exposure*(default_rate-clean_rate)/100,2) AS estimated_excess_exposure,
       ROUND(SUM(eligible_exposure*(default_rate-clean_rate)/100) OVER (),2) AS portfolio_year_adjusted_exposure
FROM trends ORDER BY issue_year,quality_label;
