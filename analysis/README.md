# Reproducing the reported results

From the repository root, run:

```sh
Rscript --vanilla analysis/reproduce.R
```

Only base R is required. An optional output directory after the script name writes four CSVs with full-precision recomputed results. No example or synthetic observations are used. The script can run offline, including from another working directory.

## What this reproduces

| Input under `data/` | Computation performed publicly | Boundary |
|---|---|---|
| `sequence_counts.csv` | Totals across the four adjacent transitions and eight three-evening sequences. Every sequence includes eight people. | Group counts, not individual schedules. |
| `group_profiles.csv` | The report plots ten scheduled samples in each condition; means are rounded to two decimals. Repeated evenings were averaged within each person before giving each of the same eight people equal weight in every cell. | Only pooled concentrations at hours relative to habitual bedtime; no individual trajectory or other population available for subtraction. |
| `model_coefficients.csv` | Exponentiate the fitted log coefficients; compute nominal 95% Wald intervals and nominal two-sided p values from the supplied SEs. For the acute effect report 100 × (1 − bright/dim AUC ratio), reversing the interval endpoints. | Post-fit calculations for the eight-person primary set. No simulated or fitted person-specific effects. |
| `model_joint.csv` | Subtract the additive model log likelihood from the interaction model log likelihood, multiply by two and compute the upper tail of the chi-squared distribution with two degrees of freedom. | Three within-population comparisons, all on the same eligible observations within each model pair. This is not a joint comparison of independently fitted marginal contrasts. |
| `pair_moments.csv` | Recompute the equal-participant mean of the condition-mean suppression percentages, expected mean over one randomly selected dim and bright evening per person, and median, central 95% and negative fraction of the study's 20,000 selections. | Summaries aggregate across all eight people. This reproduces the reported selection statistics, **not** a new draw of participant evenings. The central 95% is not a population confidence interval. |
| `all_completer_comparison.csv` | Print the published nine-completer sensitivity comparisons to manuscript precision. | Static comparison: no addition of exact moments or paired likelihoods for a group which differs from the primary group by one person. |

`current` describes the test evening, `lag_one` the preceding evening and `lag_two` two evenings before the test. For a lag coefficient, the ratio describes the level of AUC at fixed current light. The interaction describes how earlier bright versus dim light multiplies the current bright/dim AUC ratio, **not** a change in percentage points of suppression. A ratio above one is consistent with weaker suppression. The `original` adjustment includes visit in the acute model only; `visit` includes it in all models. `person_room` adds a crossed room-evening intercept. The acute model is consequently the same in both participant-only adjustment sets.

In the pair file, `sum_mean_auc_ratios` sums each person's mean bright AUC divided by mean dim AUC; `sum_mean_pair_ratios` first averages every bright/dim evening ratio within each person, then sums those person means. Subtracting either sum divided by eight from one and multiplying by 100 gives the two different estimands. Each draw behind `p025`, `p500` and `p975` was the **mean suppression percentage across eight people**, with a dim and bright evening selected uniformly within each person. The two bounding order statistics per quantile permit exact type-7 interpolation: for probability p and n draws, use the fractional part of 1 + (n − 1) × p. No individual minima, maxima, draw-by-person matrix or per-person moments are released.

## Optional re-fitting of the mixed models

`fit_models.R` contains the fitting routine (gamma mixed models, log link, `lme4::glmer`). Running this separate route requires linked, locally held observations. The file is not bundled, and substituting group means into these models is invalid. The public aggregate route above does **not** claim an independent refit.

```sh
Rscript --vanilla analysis/fit_models.R local-evenings.csv local-output
```

Install the project's locked version of **lme4** (and its dependencies) before this command. The first argument must contain these columns:

| Column | Meaning |
|---|---|
| `person` | Consistent local unit across that person's evenings. Do not enter names. |
| `room` | Shared exposure occasion; the same value for everyone attending together. No dates are required. |
| `exp_session` | Visit number counted from one. For comparison with the paper the common complete-history set begins at visit three. |
| `current`, `lag_one`, `lag_two` | Bright = 1, dim = 0. Require consecutive, valid exposures. Never bridge a gap. |
| `intervention` | Positive AUC of measured salivary melatonin, integrating the three exposure samples at their actual collection times in hours (pg·h/mL). This is approximately one hour within the 90-minute bright interval. |
| `reference` | Logical TRUE/FALSE membership of the reference-qualified group, constant within person. The post hoc study rule required at least one complete dim evening with a peak of at least 2.3 pg/mL. Both group memberships are needed for the full sensitivity comparison. |

Supply one row per eligible person-evening and no missing input values. All models use this same complete set within each population. Both populations enter the routine; it returns aggregate fixed-effect estimates and log likelihoods to the local output directory. Review lme4 convergence/singularity warnings if fitting new data. No parameter tuning was added to force convergence. This route does not reconstruct the upstream sample processing, time-course or wearable models. In the source workspace it was run against the observed data: all 30 target contrasts across 24 fits and six joint tests agreed with the original analysis at the expected numerical tolerance.
