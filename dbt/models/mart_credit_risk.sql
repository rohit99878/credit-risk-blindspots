-- Credit Risk Blind Spots | Rohit Mendhekar
WITH staged AS (
    SELECT * FROM {{ ref('stg_loans') }}
)
SELECT *,
    CASE
        WHEN interest_rate IS NULL THEN 'Unknown'
        WHEN interest_rate < 8 THEN 'Very Low Risk'
        WHEN interest_rate < 12 THEN 'Low Risk'
        WHEN interest_rate < 16 THEN 'Medium Risk'
        WHEN interest_rate < 20 THEN 'High Risk'
        ELSE 'Very High Risk'
    END AS interest_rate_band,
    CASE
        WHEN annual_income IS NULL THEN 'Unknown'
        WHEN annual_income < 30000 THEN 'Low Income'
        WHEN annual_income < 60000 THEN 'Lower Middle'
        WHEN annual_income < 100000 THEN 'Middle'
        WHEN annual_income < 150000 THEN 'Upper Middle'
        ELSE 'High Income'
    END AS income_segment,
    CASE
        WHEN debt_to_income IS NULL THEN 'Unknown'
        WHEN debt_to_income < 10 THEN 'Healthy'
        WHEN debt_to_income < 20 THEN 'Manageable'
        WHEN debt_to_income < 35 THEN 'Elevated'
        ELSE 'Risky'
    END AS dti_category,
    CASE quality_label
        WHEN 'CLEAN' THEN 1
        WHEN 'MINOR_ISSUE' THEN 2
        WHEN 'SUSPECT' THEN 3
        WHEN 'DIRTY' THEN 4
    END AS quality_score,
    -- Original principal associated with defaults, not realized loss.
    ROUND(loan_amount * is_default, 2) AS defaulted_loan_amount,
    -- Association only; unknown outcomes remain NULL.
    CASE
        WHEN is_default IS NULL THEN NULL
        WHEN is_default = 1 AND total_issues > 0 THEN 1
        ELSE 0
    END AS default_with_quality_flags
FROM staged
