# Reproducibility code

R scripts that reproduce every table, figure, and in-text number in
`manuscript/redefinenullhypothesis_stats.qmd` ("Redefining the Null Hypothesis", Kim & Shin).

## How to run

```bash
cd code
Rscript run_all.R        # about 3 minutes
```

`run_all.R` runs the numbered scripts in order. Each script can also be run alone from
the `code/` directory (`Rscript 01_table1_typeI.R`); all of them `source("00_setup.R")`.
Outputs (CSV and vector PDF) are written to `code/output/`, together with `sessionInfo.txt`.

`05_natality_data.R` downloads the 2023 US natality public-use file (230 MB) from the
National Center for Health Statistics into `code/data/` on its first run and needs the
command-line tools `unzip` and `cut`. Its output, `output/natality2023_summary.csv`
(group sizes, means and SDs of birth weight), is all that the manuscript and
`06_table3_realdata.R` use, and it is included in the repository.

Required packages: `data.table`, `magrittr`, `ggplot2`, `scales`, `MASS`.

The manuscript itself (PDF, DOCX, and the arXiv LaTeX package) is built from the single
source `manuscript/redefinenullhypothesis_stats.qmd` with `bash manuscript/build.sh`
(requires Quarto, TinyTeX/TeX Live, Python 3 with `lxml`, and additionally `knitr`,
`kableExtra`, `flextable`).

## Scripts

| Script | Reproduces | Seed | Output |
|---|---|---|---|
| `00_setup.R` | Packages and core functions: p-value, rejection probability, critical values of the uncertainty-adjusted, Hodges-Lehmann and interval-criterion tests, sample size (Equation 17), threshold tests and delta* (Section 3.2), c_m (Equation 18) | - | - |
| `01_table1_typeI.R` | Table 1: point null, distributional null split by \|mu\| < delta, and fixed effect at the threshold (exact and 10,000 replicates) | 2024 | `table1_typeI.csv` |
| `02_fig1_3_methods.R` | Figures 1-3 and the numbers quoted in Sections 2.2 and 2.5 (deterministic) | - | `fig1_*.pdf`, `fig2_*.pdf`, `fig3_*.pdf`, `methods_numbers.csv` |
| `03_fig4_power.R` | Figure 4: exact power curves and simulated points (5,000 replicates) | 2024 | `fig4_power.csv/.pdf` |
| `04_table2_fig5_fixed.R` | Table 2 (fixed effects near the threshold, exact and 10,000 replicates) and Figure 5 (exact rejection curves) | 2024 | `table2_fixed.csv`, `fig5_curves.csv`, `fig5_fixed.pdf` |
| `05_natality_data.R` | Downloads and summarizes the 2023 US natality file (Section 3.2) | - | `natality2023_summary.csv` |
| `06_table3_realdata.R` | Table 3 and Section 3.2: `MASS::birthwt` (unadjusted and adjusted) and natality comparisons with delta = 100 g | - | `table3_realdata.csv`, `birthwt_implied_tau.csv` |
| `07_fig6_samplesize.R` | Figure 6, checks of the sample size formula for power 0.8 to 0.999, and a power simulation (50,000 replicates) | 2024 | `fig6_samplesize.pdf`, `samplesize_highpower.csv`, `samplesize_verification.csv` |
| `08_welch_multiple_check.R` | Section 2.4.3 (size of the unequal-variance extension, 24 scenarios x 20,000 replicates) and Section 5.3 (c_m and family-wise error rates) | 2024 | `welch_check.csv`, `multiple_cm.csv` |

Each simulation script calls `set.seed(2024)` immediately before its simulation, matching
the corresponding chunk in the manuscript source, so the numbers are identical to those in
the rendered manuscript.
