-- Credit Risk Blind Spots | Rohit Mendhekar
-- Preserve numeric NULLs and original audit flags.
WITH source AS (
    SELECT * FROM {{ source('public', 'loans_raw') }}
)
SELECT
    id,
    loan_amnt AS loan_amount,
    funded_amnt AS funded_amount,
    TRIM(term) AS loan_term,
    int_rate AS interest_rate,
    grade AS risk_grade,
    sub_grade AS risk_sub_grade,
    purpose AS loan_purpose,
    issue_d,
    issue_year,
    COALESCE(emp_length, 'Unknown') AS employment_years,
    home_ownership,
    annual_inc AS annual_income,
    verification_status,
    addr_state AS state,
    CASE WHEN dti >= 0 THEN dti END AS debt_to_income,
    revol_util AS revolving_utilization,
    open_acc AS open_accounts,
    pub_rec AS public_records,
    mort_acc AS mortgage_accounts,
    pub_rec_bankruptcies AS bankruptcies,
    delinq_2yrs AS delinquencies_2yr,
    total_acc AS total_accounts,
    revol_bal AS revolving_balance,
    earliest_cr_line,
    flag_emp_missing,
    flag_income_zero,
    flag_income_extreme,
    flag_high_utilization,
    flag_dti_extreme,
    flag_dti_negative,
    flag_home_nonstandard,
    flag_null_any,
    total_issues,
    quality_label,
    is_default,
    loan_status
FROM source
