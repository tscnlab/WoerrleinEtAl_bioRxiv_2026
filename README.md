# Carryover effects in melatonin suppression

Open analysis materials for the study by Letizia Woerrlein, Bilge Kobas, Johannes Zauner, Siobhan Rockcastle and Manuel Spitschan ([ISRCTN38107747](https://www.isrctn.com/ISRCTN38107747)). The experiment used repeated dim and bright evenings to distinguish acute melatonin suppression from effects of light on preceding evenings.

**[Read the self-contained public results report](report.html).** On GitHub, choose **Download raw file** and open the saved HTML in a browser. The report works offline; it contains the text, tables and figures in one file. [Read the Quarto source](report.qmd) or run `make report` to rebuild it from the public inputs. It is an aggregate results report, not a copy of the full manuscript or participant-level supplement.

## What reproduces from a public clone?

| Component | Input in this repository | What runs |
|---|---|---|
| Exposure-sequence coverage, mean dim/bright profiles and reported melatonin-model contrasts | Aggregate counts, 20 rounded condition-by-time means (eight people each), fitted fixed-effect summaries and pooled moments in [analysis/data](analysis/data) | [Base-R checks](analysis/README.md) recompute corresponding reported quantities. The report plots the group means. Fitted coefficients are model **outputs**, not independently fitted here. |
| Chamber-light characterization, Figure S21 and the corresponding Table S5 ranges | [Original JETI exports](public_materials/light/20250526_jeti_data.zip), recording equipment measurements only | [Quarto notebook](code/JETI_Spectral_Characterization.qmd) recalculates illuminance and melanopic EDI, identifies repeated exports, and plots all nine distinct irradiance spectra. |

This repository is public; no account or access request is needed to download its contents. It does **not** release participant-level inputs or reconstruct all the models in the paper. The public summaries alone cannot independently refit the human-data models. The [fitting code](analysis/fit_models.R) is available for researchers who have suitable, separately authorized local data. No synthetic data are substituted. The registry link above is a study record, not a publication DOI.

## Reproduce the results

Run commands from the repository root. Start with the small checks, which need only Python 3.9+ (standard library) and base R:

```sh
make verify
make results
```

For the spectral analysis, use R 4.5.0 and the versions in `renv.lock`. If needed, install [renv 1.2.4](https://cran.r-project.org/package=renv) from CRAN (or its version archive), then run `make restore`. This restores packages from CRAN and the pinned ggthemr GitHub revision; internet access and compiler/system libraries may be needed. With Quarto (tested with 1.6.43), XeLaTeX with the `lineno` package, and a legally installed Arial font, run:

```sh
make spectra        # figure, source inventory and Quarto HTML/PDF
make check-spectra  # compare instrument-derived quantities with the archived reference
make report         # rebuild the standalone report.html in the repository root
```

`make all` runs the results, spectral notebook and checks after the dependencies are installed. R uses the project-local library. To use an already installed copy of the locked library, set `PUBLIC_R_LIB` to its absolute path. Font and graphics libraries can affect pixels across machines; the source-integral and numerical checks do not depend on bit-identical PDFs. Generated files are local build outputs, not source data. See [the audit and data boundaries](PRIVACY.md) and [licensing](LICENSING.md) before reuse.

### Optional: refit the models on authorized local observations

The default report calculates contrasts, intervals and tests using released model summaries. To **fit** the acute, lag and interaction models, obtain separately authorized observations and prepare a CSV as specified in the [input dictionary and model notes](analysis/README.md). Provide only the required fields: person, shared room-evening, visit number, current and two preceding conditions, intervention AUC, and reference-set membership. Keep the CSV **outside the clone**.

```sh
make refit-report OBSERVATIONS="/absolute/private/location/eligible-evenings.csv"
```

This opt-in render fits the models from those rows and uses the resulting estimates for the model tables, joint tests and model figure. The other displays still use the public aggregate or instrument data. It writes one explicitly marked, private `local-refit/report.html`; no observations are copied into the repository. The folder is ignored by Git. This route never replaces the distributed `report.html`. Do not distribute local refits without a separate disclosure review.

## Attribution

Please credit Woerrlein, Kobas, Zauner, Rockcastle and Spitschan, *Carryover effects in melatonin suppression*, identify this repository revision and indicate any changes when reusing the openly licensed data. Use the paper's eventual bibliographic citation when available.
