-- Credit Risk Blind Spots | Rohit Mendhekar
-- Run only in credit_risk_db_v2. Three reporting views for Power BI.
-- All volumes include unknown outcomes; rates use known outcomes only.
-- Exposure means original loan amount, not outstanding balance or actual loss.
BEGIN;
DO $$ BEGIN
    IF current_database() <> 'credit_risk_db_v2' THEN
        RAISE EXCEPTION 'Connect to credit_risk_db_v2 before running this file';
    END IF;
END $$;
DROP VIEW IF EXISTS vw_quality_default;
DROP VIEW IF EXISTS vw_regional_risk;
DROP VIEW IF EXISTS vw_grade_variance;

-- VIEW 1: Executive overview (one row per observed quality label).
-- Year-adjusted exposure uses unrounded cohort rates, as in Query 7.
CREATE VIEW vw_quality_default AS
WITH yearly AS (
    SELECT issue_year, quality_label,
           AVG(is_default) AS default_fraction,
           COALESCE(SUM(loan_amnt) FILTER (WHERE is_default IS NOT NULL),0) AS eligible_exposure
    FROM loans_raw GROUP BY issue_year, quality_label
), adjusted AS (
    SELECT y.quality_label,
           SUM(y.eligible_exposure * (y.default_fraction-c.default_fraction)) AS year_adjusted_excess_exposure
    FROM yearly y LEFT JOIN yearly c
      ON y.issue_year=c.issue_year AND c.quality_label='CLEAN'
    GROUP BY y.quality_label
), summary AS (
    SELECT quality_label, COUNT(*) AS total_loans,
           COUNT(is_default) AS known_outcomes,
           COUNT(*)-COUNT(is_default) AS unknown_outcomes,
           COUNT(*) FILTER (WHERE is_default=1) AS total_defaults,
           AVG(is_default)*100 AS raw_default_rate,
           ROUND(AVG(is_default)*100,2) AS default_rate,
           ROUND(100.0*COUNT(is_default)/COUNT(*),2) AS outcome_coverage,
           SUM(loan_amnt) AS total_exposure,
           COALESCE(SUM(loan_amnt) FILTER (WHERE is_default IS NOT NULL),0) AS eligible_exposure,
           COALESCE(SUM(loan_amnt) FILTER (WHERE is_default=1),0) AS defaulted_loan_amount,
           ROUND(AVG(loan_amnt),2) AS avg_loan_amount,
           ROUND(AVG(int_rate),2) AS avg_interest_rate,
           ROUND(AVG(CASE WHEN dti>=0 THEN dti END),2) AS avg_dti,
           SUM(flag_emp_missing) AS emp_missing_count,
           SUM(flag_high_utilization) AS high_utilization_count,
           SUM(flag_income_zero) AS income_zero_count,
           SUM(flag_income_extreme) AS income_extreme_count,
           SUM(flag_dti_extreme) AS dti_extreme_count
    FROM loans_raw GROUP BY quality_label
)
SELECT s.quality_label,s.total_loans,s.known_outcomes,s.unknown_outcomes,
       s.total_defaults,s.default_rate,s.outcome_coverage,
       ROUND(s.raw_default_rate-b.raw_default_rate,2) AS gap_vs_clean_pp,
       s.total_exposure,s.eligible_exposure,s.defaulted_loan_amount,
       s.avg_loan_amount,s.avg_interest_rate,s.avg_dti,
       s.emp_missing_count,s.high_utilization_count,s.income_zero_count,
       s.income_extreme_count,s.dti_extreme_count,
       ROUND(a.year_adjusted_excess_exposure,4) AS year_adjusted_excess_exposure
FROM summary s LEFT JOIN adjusted a USING (quality_label)
LEFT JOIN summary b ON b.quality_label='CLEAN';
-- Calculate with unrounded rates; round final exposure proxies to 4 decimals.
-- DIRTY has no records and therefore no row.

-- VIEW 2: Regional risk (one row per region and observed quality label).
CREATE VIEW vw_regional_risk AS
SELECT sr.region, sr.region_group, l.quality_label,
       COUNT(*) AS total_loans,
       COUNT(l.is_default) AS known_outcomes,
       COUNT(*)-COUNT(l.is_default) AS unknown_outcomes,
       COUNT(*) FILTER (WHERE l.is_default=1) AS total_defaults,
       ROUND(AVG(l.is_default)*100,2) AS default_rate,
       ROUND(100.0*COUNT(l.is_default)/COUNT(*),2) AS outcome_coverage,
       SUM(l.loan_amnt) AS total_exposure,
       COALESCE(SUM(l.loan_amnt) FILTER (WHERE l.is_default IS NOT NULL),0) AS eligible_exposure,
       ROUND(AVG(l.loan_amnt),2) AS avg_loan_amount,
       ROUND(AVG(l.total_issues),4) AS avg_quality_issues,
       SUM(l.flag_null_any) AS null_flag_count,
       COUNT(l.is_default)>30 AS sample_size_ok
FROM loans_raw l JOIN state_region sr ON l.addr_state=sr.addr_state
GROUP BY sr.region,sr.region_group,l.quality_label;

-- VIEW 3: Grade variance (one row per grade and observed quality label).
-- Assumed rates are illustrative; same-grade CLEAN is the observed reference.
-- No minimum cohort filter in reporting views: preserve portfolio totals.
CREATE VIEW vw_grade_variance AS
WITH cohorts AS (
    SELECT grade,quality_label,COUNT(*) AS total_loans,
           COUNT(is_default) AS known_outcomes,
           COUNT(*) FILTER (WHERE is_default=1) AS total_defaults,
           AVG(is_default)*100 AS rate,
           SUM(loan_amnt) AS total_exposure,
           COALESCE(SUM(loan_amnt) FILTER (WHERE is_default IS NOT NULL),0) AS eligible_exposure
    FROM loans_raw GROUP BY grade,quality_label
)
SELECT g.grade,g.risk_category,g.assumed_default_rate,c.quality_label,
       c.total_loans,c.known_outcomes,c.total_loans-c.known_outcomes AS unknown_outcomes,
       c.total_defaults,ROUND(100.0*c.known_outcomes/c.total_loans,2) AS outcome_coverage,
       ROUND(c.rate,2) AS actual_rate,
       ROUND(c.rate-g.assumed_default_rate,2) AS variance_pp,
       ROUND(b.rate,2) AS clean_default_rate,
       ROUND(c.rate-b.rate,2) AS gap_vs_clean_pp,
       c.known_outcomes>30 AS sample_size_ok,
       c.total_exposure,c.eligible_exposure,
       ROUND(c.eligible_exposure*(c.rate-g.assumed_default_rate)/100,4) AS estimated_excess_exposure_vs_assumed,
       ROUND(c.eligible_exposure*(c.rate-b.rate)/100,4) AS estimated_excess_exposure_vs_grade_clean
FROM cohorts c JOIN grade_risk_profile g ON c.grade=g.grade
LEFT JOIN cohorts b ON c.grade=b.grade AND b.quality_label='CLEAN';
COMMIT;

-- VALIDATION 1: Expected three view names.
SELECT table_name FROM information_schema.views
WHERE table_schema='public' AND table_name IN
('vw_quality_default','vw_regional_risk','vw_grade_variance') ORDER BY table_name;

-- VALIDATION 2: Complete previews (run each SELECT separately).
SELECT * FROM vw_quality_default ORDER BY default_rate DESC NULLS LAST;
SELECT * FROM vw_regional_risk ORDER BY region,quality_label;
SELECT * FROM vw_grade_variance ORDER BY grade,quality_label;

-- VALIDATION 3: Each view must reconcile to the same portfolio totals.
-- Expected: 2260668 total, 1348099 known, 912569 unknown, 269360 defaults,
-- 34016115925 total exposure, 19424757025 eligible exposure, 19.98% rate.
SELECT 'quality' AS view_name,SUM(total_loans) AS total_loans,
       SUM(known_outcomes) AS known_outcomes,SUM(unknown_outcomes) AS unknown_outcomes,
       SUM(total_defaults) AS total_defaults,SUM(total_exposure) AS total_exposure,
       SUM(eligible_exposure) AS eligible_exposure,
       ROUND(100.0*SUM(total_defaults)/NULLIF(SUM(known_outcomes),0),2) AS default_rate
FROM vw_quality_default
UNION ALL
SELECT 'regional',SUM(total_loans),SUM(known_outcomes),SUM(unknown_outcomes),SUM(total_defaults),
       SUM(total_exposure),SUM(eligible_exposure),
       ROUND(100.0*SUM(total_defaults)/NULLIF(SUM(known_outcomes),0),2)
FROM vw_regional_risk
UNION ALL
SELECT 'grade',SUM(total_loans),SUM(known_outcomes),SUM(unknown_outcomes),SUM(total_defaults),
       SUM(total_exposure),SUM(eligible_exposure),
       ROUND(100.0*SUM(total_defaults)/NULLIF(SUM(known_outcomes),0),2)
FROM vw_grade_variance;

-- VALIDATION 4: Expected 63404449.69 (same-year CLEAN benchmark).
SELECT ROUND(SUM(year_adjusted_excess_exposure),2) AS portfolio_year_adjusted_exposure
FROM vw_quality_default;

-- Power BI: calculate rates as 100*SUM(total_defaults)/SUM(known_outcomes).
-- Never average precomputed rates or grade CLEAN benchmarks.
-- Grade exposure proxies use different benchmarks from the overview; do not combine.
-- Flag counts and descriptive averages refer to all loans, not only known outcomes.
-- Small cohorts remain for reconciliation; use sample_size_ok for cohort charts,
-- not portfolio totals. The >30 threshold is analyst-defined.
