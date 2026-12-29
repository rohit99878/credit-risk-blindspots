-- Credit Risk Blind Spots
-- Author: Rohit Mendhekar
-- Run on a fresh credit_risk_db_v2 database only.
-- Existing loaded database: execute only Section 5 for final validation.
-- Raw scored values are preserved; standardization occurs in dbt staging.

SELECT current_database();

-- SECTION 1 — CREATE TABLES

-- Main table
CREATE TABLE loans_raw (
    id                      VARCHAR(20) PRIMARY KEY,
    loan_amnt               NUMERIC,
    funded_amnt             NUMERIC,
    term                    VARCHAR(20),
    int_rate                NUMERIC,
    grade                   VARCHAR(5),
    sub_grade               VARCHAR(5),
    emp_length              VARCHAR(20),
    home_ownership          VARCHAR(20),
    annual_inc              NUMERIC,
    verification_status     VARCHAR(50),
    issue_d                 VARCHAR(10),
    loan_status             VARCHAR(100),
    purpose                 VARCHAR(50),
    addr_state              VARCHAR(5),
    dti                     NUMERIC,
    delinq_2yrs             NUMERIC,
    earliest_cr_line        VARCHAR(20),
    open_acc                NUMERIC,
    pub_rec                 NUMERIC,
    revol_bal               NUMERIC,
    revol_util              NUMERIC,
    total_acc               NUMERIC,
    mort_acc                NUMERIC,
    pub_rec_bankruptcies    NUMERIC,
    issue_year              INTEGER,
    flag_emp_missing        INTEGER,
    flag_income_zero        INTEGER,
    flag_income_extreme     INTEGER,
    flag_high_utilization   INTEGER,
    flag_dti_extreme        INTEGER,
    flag_dti_negative       INTEGER,
    flag_home_nonstandard   INTEGER,
    flag_null_any           INTEGER,
    total_issues            INTEGER,
    quality_label           VARCHAR(20),
    is_default              INTEGER
);




SELECT COUNT(*) AS total_columns
FROM information_schema.columns
WHERE table_schema = 'public'
  AND table_name = 'loans_raw';


-- SECTION 2 — LOAD DATA

-- Load the full V2 dataset
COPY loans_raw
FROM '/path/to/loans_final_scored_v2.csv'
DELIMITER ','
CSV HEADER;


-- Verify load against Python validation
SELECT
    COUNT(*) AS total_loans,
    COUNT(DISTINCT id) AS unique_ids,
    COUNT(is_default) AS known_outcomes,
    SUM(is_default) AS default_loans,
    COUNT(*) FILTER (WHERE is_default = 0) AS non_default_loans,
    COUNT(*) FILTER (WHERE is_default IS NULL) AS unknown_outcomes,
    COUNT(*) FILTER (WHERE quality_label = 'CLEAN') AS clean,
    COUNT(*) FILTER (WHERE quality_label = 'MINOR_ISSUE') AS minor_issue,
    COUNT(*) FILTER (WHERE quality_label = 'SUSPECT') AS suspect,
    COUNT(*) FILTER (WHERE quality_label = 'DIRTY') AS dirty
FROM loans_raw;

-- SECTION 3 — CREATE LOOKUP TABLES
CREATE TABLE state_region (
    addr_state VARCHAR(5) PRIMARY KEY,
    state_name VARCHAR(50),
    region VARCHAR(30),
    region_group VARCHAR(20)
);

CREATE TABLE grade_risk_profile (
    grade VARCHAR(5) PRIMARY KEY,
    risk_category VARCHAR(30),
    assumed_default_rate NUMERIC
);

COMMENT ON COLUMN grade_risk_profile.assumed_default_rate IS
'Analyst-assumed benchmark (%), not an official Lending Club rate';

SELECT table_name FROM information_schema.tables
WHERE table_schema = 'public' ORDER BY table_name;

-- SECTION 4 — INSERT LOOKUP DATA
-- State to region mapping
INSERT INTO state_region (addr_state, state_name, region, region_group) VALUES
('CT', 'Connecticut',          'New England',      'Northeast'),
('ME', 'Maine',                'New England',      'Northeast'),
('MA', 'Massachusetts',        'New England',      'Northeast'),
('NH', 'New Hampshire',        'New England',      'Northeast'),
('RI', 'Rhode Island',         'New England',      'Northeast'),
('VT', 'Vermont',              'New England',      'Northeast'),
('NJ', 'New Jersey',           'Mid Atlantic',     'Northeast'),
('NY', 'New York',             'Mid Atlantic',     'Northeast'),
('PA', 'Pennsylvania',         'Mid Atlantic',     'Northeast'),
('IL', 'Illinois',             'East North Central','Midwest'),
('IN', 'Indiana',              'East North Central','Midwest'),
('MI', 'Michigan',             'East North Central','Midwest'),
('OH', 'Ohio',                 'East North Central','Midwest'),
('WI', 'Wisconsin',            'East North Central','Midwest'),
('IA', 'Iowa',                 'West North Central','Midwest'),
('KS', 'Kansas',               'West North Central','Midwest'),
('MN', 'Minnesota',            'West North Central','Midwest'),
('MO', 'Missouri',             'West North Central','Midwest'),
('NE', 'Nebraska',             'West North Central','Midwest'),
('ND', 'North Dakota',         'West North Central','Midwest'),
('SD', 'South Dakota',         'West North Central','Midwest'),
('DE', 'Delaware',             'South Atlantic',   'South'),
('FL', 'Florida',              'South Atlantic',   'South'),
('GA', 'Georgia',              'South Atlantic',   'South'),
('MD', 'Maryland',             'South Atlantic',   'South'),
('NC', 'North Carolina',       'South Atlantic',   'South'),
('SC', 'South Carolina',       'South Atlantic',   'South'),
('VA', 'Virginia',             'South Atlantic',   'South'),
('WV', 'West Virginia',        'South Atlantic',   'South'),
('DC', 'District of Columbia', 'South Atlantic',   'South'),
('AL', 'Alabama',              'East South Central','South'),
('KY', 'Kentucky',             'East South Central','South'),
('MS', 'Mississippi',          'East South Central','South'),
('TN', 'Tennessee',            'East South Central','South'),
('AR', 'Arkansas',             'West South Central','South'),
('LA', 'Louisiana',            'West South Central','South'),
('OK', 'Oklahoma',             'West South Central','South'),
('TX', 'Texas',                'West South Central','South'),
('AZ', 'Arizona',              'Mountain',         'West'),
('CO', 'Colorado',             'Mountain',         'West'),
('ID', 'Idaho',                'Mountain',         'West'),
('MT', 'Montana',              'Mountain',         'West'),
('NV', 'Nevada',               'Mountain',         'West'),
('NM', 'New Mexico',           'Mountain',         'West'),
('UT', 'Utah',                 'Mountain',         'West'),
('WY', 'Wyoming',              'Mountain',         'West'),
('AK', 'Alaska',               'Pacific',          'West'),
('CA', 'California',           'Pacific',          'West'),
('HI', 'Hawaii',               'Pacific',          'West'),
('OR', 'Oregon',               'Pacific',          'West'),
('WA', 'Washington',           'Pacific',          'West');

SELECT COUNT(*) AS total_states, COUNT(DISTINCT addr_state) AS distinct_states
FROM state_region;

SELECT region_group, COUNT(*) AS states
FROM state_region GROUP BY region_group ORDER BY region_group;

-- Assumed grade benchmarks
INSERT INTO grade_risk_profile 
    (grade, risk_category, assumed_default_rate) VALUES
('A', 'Very Low Risk',        5.0),
('B', 'Low Risk',             8.0),
('C', 'Medium Risk',          13.0),
('D', 'High Risk',            18.0),
('E', 'Very High Risk',       24.0),
('F', 'Speculative',          30.0),
('G', 'Highly Speculative',   35.0);

SELECT * FROM grade_risk_profile ORDER BY grade;

-- Expect zero unmatched states and grades
SELECT DISTINCT l.addr_state FROM loans_raw l
LEFT JOIN state_region s ON l.addr_state = s.addr_state
WHERE s.addr_state IS NULL;

SELECT DISTINCT l.grade FROM loans_raw l
LEFT JOIN grade_risk_profile g ON l.grade = g.grade
WHERE g.grade IS NULL;

-- Expect 2,260,668 rows for each join
SELECT COUNT(*) AS state_join_records FROM loans_raw l
JOIN state_region s ON l.addr_state = s.addr_state;

SELECT COUNT(*) AS grade_join_records FROM loans_raw l
JOIN grade_risk_profile g ON l.grade = g.grade;

-- SECTION 5 — DATA INTEGRITY VALIDATION
-- No in-place updates: retain original scored values and flags.
-- Expected: 2260668, 583, 7343, 2, 1232, 9 respectively.
SELECT
    COUNT(*) AS total_loans,
    COUNT(*) FILTER (WHERE annual_inc > 1000000) AS extreme_income,
    COUNT(*) FILTER (WHERE revol_util > 100) AS high_utilization,
    COUNT(*) FILTER (WHERE dti < 0) AS negative_dti,
    COUNT(*) FILTER (WHERE home_ownership IN ('ANY', 'OTHER', 'NONE')) AS nonstandard_home,
    COUNT(DISTINCT loan_status) AS distinct_loan_statuses
FROM loans_raw;

-- Verify the original indicator flags agree with the preserved values.
-- Expected: zero mismatches for each flag.
SELECT
    COUNT(*) FILTER (WHERE flag_income_extreme IS DISTINCT FROM CASE WHEN annual_inc > 1000000 THEN 1 ELSE 0 END) AS income_flag_mismatches,
    COUNT(*) FILTER (WHERE flag_high_utilization IS DISTINCT FROM CASE WHEN revol_util > 100 THEN 1 ELSE 0 END) AS utilization_flag_mismatches,
    COUNT(*) FILTER (WHERE flag_dti_negative IS DISTINCT FROM CASE WHEN dti < 0 THEN 1 ELSE 0 END) AS dti_flag_mismatches,
    COUNT(*) FILTER (WHERE flag_home_nonstandard IS DISTINCT FROM CASE WHEN home_ownership IN ('ANY', 'OTHER', 'NONE') THEN 1 ELSE 0 END) AS home_flag_mismatches
FROM loans_raw;
