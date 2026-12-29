# Credit Risk Blind Spots

**Rohit Mendhekar** · Consumer credit analytics · Python, PostgreSQL, dbt Core and Power BI

Among loans with known outcomes, **26.85% of loans with one quality flag defaulted**, compared with **19.55% of loans with no flags**. The gap was **7.31 percentage points** using unrounded rates. Missing employment length accounted for 145,162 of the 148,261 single-flag loans (97.9%).

[Power BI workbook](dashboard/Credit_Risk_Blind_Spots.pbix) · [Python audit](notebooks/01_data_quality_audit.ipynb) · [SQL analysis](sql/02_analysis.sql) · [Reproduction steps](#how-to-run)

![Executive overview of loan volume, observed default rates and year-adjusted excess exposure](dashboard/01_executive_overview.png)

## What should a credit analyst investigate?

**Start with how employment length is recorded.** Across all quality groups, 146,907 loans lacked this field. Of the 78,550 with known outcomes, 21,150 defaulted (26.93%). This was 7.37 percentage points higher than the rate for loans with employment length recorded. This comparison includes loans with other flags, so it differs from the single-flag comparison above.

A practical follow-up would be to distinguish unanswered questions from cases where employment length does not apply. The observed association alone cannot establish why the field is missing or whether collecting it would change repayment outcomes.

## Portfolio and outcome definition

The [Lending Club accepted-loan dataset](https://www.kaggle.com/datasets/wordsforthewise/lending-club) covers 2007 through 2018 Q4. The audit removed 33 summary and header rows from 2,260,701 source records. It retained 25 of 151 source columns covering borrower characteristics, loan terms, credit history, geography, origination date, identifiers and outcomes. The scored export contains 37 columns.

| Portfolio measure | Result |
|---|---:|
| Unique loans | 2,260,668 |
| Loans with at least one quality flag | 150,006 (6.64%) |
| Known outcomes | 1,348,099 (59.63%) |
| Unknown outcomes | 912,569 (40.37%) |
| Observed defaults | 269,360 |
| Observed default rate | 19.98% |
| Original principal across all loans | $34,016,115,925 |
| Original principal with known outcomes | $19,424,757,025 |

Fully paid loans receive 0. Charged-off loans and loans marked Default receive 1. The two legacy credit-policy statuses follow their stated repayment outcome. Current, grace-period and late loans retain a NULL outcome.

The audit measures flag prevalence across all loans. For each dashboard selection, the observed default rate equals **total defaults divided by total known outcomes**. This gives each eligible loan equal weight when groups differ in size.

## How the quality score works

The notebook sums three binary flags per loan. Each rule can add at most one point.

| Scored flag | Rule | Loans |
|---|---|---:|
| `flag_emp_missing` | Employment length missing | 146,907 |
| `flag_dti_negative` | Negative debt-to-income ratio (DTI) | 2 |
| `flag_null_any` | At least one other selected field missing, excluding mortgage account count | 4,842 |

Employment length has its own flag to prevent double counting. Mortgage account counts were missing on every loan from 2007–2011 and complete from 2013 onward. That pattern suggests a historical availability gap. Multiple rules can apply to one loan.

| Label | Points | All loans | Known outcomes | Defaults | Default rate |
|---|---:|---:|---:|---:|---:|
| CLEAN | 0 | 2,110,662 | 1,267,351 | 247,706 | 19.55% |
| MINOR_ISSUE | 1 | 148,261 | 80,341 | 21,572 | 26.85% |
| SUSPECT | 2 | 1,745 | 407 | 82 | 20.15% |
| DIRTY | 3+ | 0 | 0 | 0 | — |

The labels count triggered rules. They do not rank credit risk. Only 407 SUSPECT loans had known outcomes, and no loan met the DIRTY threshold. These results provide little evidence about loans with multiple flags.

Five separate indicators track zero income, income above $1 million, revolving utilization above 100%, DTI above 100% and nonstandard home ownership. For example, 7,343 loans exceeded 100% utilization. Such a value can reflect borrowing above a limit, so it contributes no quality points.

## Does the gap persist within comparable groups?

### Geography

MINOR_ISSUE loans had higher observed default rates than CLEAN loans in all nine US Census divisions. East South Central had the highest overall observed rate at 22.52%. The SUSPECT groups had only 13–79 known outcomes per division, so their rankings are unstable.

![Regional default rates, original principal and loan volumes across nine divisions](dashboard/02_regional_risk.png)

### Credit grade

The single-flag group had a higher observed default rate in every grade. The gap ranged from **4.99 points in grade E** to **7.90 points in grade C**. The same-grade comparison uses the observed CLEAN rate for each grade. The separate assumed benchmarks illustrate a hypothetical comparison and have no official Lending Club status.

![Observed and assumed rates, exposure and the single-flag gap within each grade](dashboard/03_grade_variance.png)

### Origination year

The single-flag group had a higher observed default rate in 11 of 12 years. The exception was 2007, when the CLEAN group contained only 20 loans. Outcome coverage fell to 11.37% in 2018, making recent years especially sensitive to which loans had resolved.

The analysis compares grades, regions and years separately. It does not adjust for all three simultaneously or establish causation.

## Estimating excess default exposure

For each origination year and quality group, the analysis multiplies the group's original principal on loans with known outcomes by its default-rate gap against CLEAN loans from that same year. Rates enter the calculation as unrounded fractions. The portfolio estimate sums positive and negative contributions.

| Benchmark | Estimated excess default exposure |
|---|---:|
| One CLEAN rate for the full portfolio | $67,182,396.29 |
| CLEAN rate for each origination year | **$63,404,449.69** |

The year adjustment reduces the estimate by $3.78 million. The remaining **$63.4 million** is a descriptive estimate based on loan counts and original principal. It excludes repayments, recoveries and loss severity. It cannot be interpreted as a realized loss or the amount a data cleanup would save.

## Repository and workflow

| Location | Purpose |
|---|---|
| [notebooks/01_data_quality_audit.ipynb](notebooks/01_data_quality_audit.ipynb) | Profile the source, score loans, analyze cohorts, plot findings and validate the exported CSV in 100,000-row chunks |
| [sql/01_setup_cleaning.sql](sql/01_setup_cleaning.sql) | Load the scored CSV into `loans_raw`, create state and grade lookups and verify preserved values |
| [sql/02_analysis.sql](sql/02_analysis.sql) | Seven analyses covering employment, states, regions, grade, assumed benchmarks, purpose and origination year |
| [sql/03_views.sql](sql/03_views.sql) | Create and reconcile the three reporting views used by Power BI |
| [dbt/models](dbt/models) | Define the source, staging and mart views, and ten generic tests |
| [dbt/tests/assert_portfolio_reconciliation.sql](dbt/tests/assert_portfolio_reconciliation.sql) | Compare source and mart totals and selected fields by loan ID |
| [dashboard](dashboard) | Power BI workbook and three PNG previews |
| [.gitignore](.gitignore) | Exclude CSV files, logs and generated dbt artifacts |

Power BI reads `vw_quality_default`, `vw_regional_risk` and `vw_grade_variance` directly from PostgreSQL. The dbt models use the same scored source in a separate transformation and testing workflow.

The staging view trims loan terms, labels missing employment as Unknown and converts negative DTI to NULL. The mart assigns missing DTI to Unknown and preserves NULL outcomes in `defaulted_loan_amount` and `default_with_quality_flags`. Its Low Income segment includes 1,667 zero-income records, identifiable by `flag_income_zero`. Interest-rate bands describe pricing thresholds.

## How to run

Use Python with Jupyter, PostgreSQL, dbt Core with the PostgreSQL adapter, and Power BI Desktop. The CSV files are excluded from Git.

1. **Run the audit.** From the repository root, install the packages and launch Jupyter in the notebook directory.

   ```bash
   python -m pip install pandas numpy matplotlib seaborn jupyter dbt-postgres
   cd notebooks
   jupyter notebook
   ```

   Place `accepted_2007_to_2018Q4.csv` beside the notebook. Run all cells in order. Confirm that `loans_final_scored_v2.csv` has 2,260,668 unique loan IDs and 37 columns.

2. **Load PostgreSQL.** Create a fresh database using the name referenced by the SQL and dbt configuration.

   ```sql
   CREATE DATABASE credit_risk_db_v2;
   ```

   Connect to that database. In `sql/01_setup_cleaning.sql`, replace the placeholder in the COPY statement with the absolute path to the scored CSV on the PostgreSQL server. The server must have read access. Run the setup script once, followed by `sql/02_analysis.sql` and `sql/03_views.sql`.

3. **Build and test dbt.** In your local `~/.dbt/profiles.yml`, configure the profile `credit_risk_dbt_v2` for the database above and schema `public`. Keep credentials outside the repository. In a new terminal at the repository root, run

   ```bash
   cd dbt
   dbt debug
   dbt build
   ```

   The recorded build passed all 11 tests across two view models, including the portfolio reconciliation.

4. **Refresh Power BI.** Download [Credit_Risk_Blind_Spots.pbix](dashboard/Credit_Risk_Blind_Spots.pbix) using GitHub's **Download raw file** button. Open it in Power BI Desktop, update the PostgreSQL connection in Data source settings and refresh. Clear slicers and verify the 19.98% observed default rate and $63.4 million year-adjusted estimate.
