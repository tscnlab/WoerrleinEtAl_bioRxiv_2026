# Light history and night-to-night variability in human melatonin suppression

Letizia Woerrlein, Bilge Kobas, Johannes Zauner, Siobhan Rockcastle and Manuel Spitschan. [Study registration: ISRCTN38107747](https://www.isrctn.com/ISRCTN38107747). [Study repository: tscnlab/WoerrleinEtAl_bioRxiv_2026](https://github.com/tscnlab/WoerrleinEtAl_bioRxiv_2026).

Does bright light on one evening change the response to light on the next? A sequence of dim and bright laboratory evenings represented all adjacent transitions and all three-evening histories. This repository starts the analysis with the reported concentrations and actual sampling times, rather than a table of previously fitted estimates.

**[Read the manuscript and supporting information together (PDF).](paper/WoerrleinEtAl.R0.Manuscript.pdf)** This is the authors’ submission manuscript, not a journal version of record.

**Reproduce the analysis:** [editable Quarto source](source-records.qmd) · [rendered HTML report](source-records.html) · [PDF report](source-records.pdf) · [source-data dictionary](docs/DATA-DICTIONARY.md). To open the standalone HTML offline, download the file rather than viewing the GitHub HTML source. The analysis report is distinct from the manuscript. It does not rebuild every numbered main and supplementary figure.

## Reproduce the results

The project uses R 4.5.0, the package versions in [renv.lock](renv.lock), Quarto with an R/knitr engine, a working XeLaTeX installation and Arial. The bundled public Git history contains the earlier aggregate report as well. Restore the environment once (requires network access to package repositories). Then run from the root of the clone:

```sh
make restore           # install pinned R packages; see below
make verify            # published inputs and data-schema audit
make source-records    # freshly integrate the source data; render HTML and PDF
make onset             # fresh fine-grid dlmoR profile fits; can take considerably longer
make spectra           # plots and summaries from the original chamber spectra
```

Install renv 1.2.4 first if it is not already available. `PUBLIC_R_LIB=/path/to/library` may point to a separately restored project library. Standard Linux builds may need package compilation dependencies, an available UTF-8 locale and the named fonts. The release neither contains commercial fonts nor installs operating-system components.

| Component | Source → calculation → result |
|---|---|
| Current and earlier evening light | [Assay and schedule](data/source) → concentration/time pairs, measured-time trapezoidal AUC and consecutive exposure histories → 24 gamma fits with nominal intervals and matched-model joint tests; eight- and nine-person estimates, visit adjustment and shared room-evening sensitivity. The source used for the reduction estimate spans approximately one hour within the 90-minute stimulus. |
| Melatonin onset | The [profile fitter](R/onset.R) estimates onset anew from each complete profile. Adjacent bright→dim vs dim→dim comparisons use current dim evenings. Details and outputs: [onset methods](docs/ONSET.md). |
| Wrist activity, personal light, vigilance | [Native source observations](docs/WEARABLES-PVT.md) → quality mask, analysis-only ten-minute display bins, and reciprocal RT → nine participant heatmaps and test-level vigilance means. Masks differ from earlier wrist plots where two devices could be linked to the same person/time; that difference is documented rather than filled in. |
| Laboratory light | The [spectral characterization notebook](code/JETI_Spectral_Characterization.qmd) uses the [JETI instrument files](public_materials/light/20250526_jeti_data.zip) to report spectral irradiance, photopic illuminance and melanopic EDI in the plane of the eyes at the seated positions. The wearable loggers measured light at the neck. |
| Core and skin temperature, interstitial glucose | [Source-to-model code](R/physiology.R) computes time profiles, exposure-phase effects and nominal intervals from the measured data. One ambiguous capsule visit does not enter the released refit. |
| Closed-item responses and diary | [Source-to-model code](R/forms.R) refits the in-session rating contrasts, sleepiness and diary outcomes from the original response fields and explicit row-adjudication tables. [Dictionary](docs/DATA-DICTIONARY.md). Room observations are available as separate source records. |

No expected effect size is used to calculate, select or reject the new mixed-model estimates. The confidence intervals describe fitted contrasts, not the distribution of possible choices of a dim-reference and bright evening. The repository's earlier [aggregate-only report](report.html) and its [Quarto source](report.qmd) document the historical first release; statements **inside that historical snapshot** about unavailable participant observations are not descriptions of the source-record release. The current [source notebook](source-records.qmd) is the independent model-rebuild entry point.

## Access and licence

The data contain linked, pseudonymous human measurements, including recorded times. Pseudonyms do not establish anonymity. See the [privacy and provenance summary](PRIVACY.md) for what was excluded and the [licence breakdown](LICENSING.md) for scope. Author-owned research code is GPL-3.0-only; released author-owned numerical data are CC BY 4.0. For attribution, identify the authors, study registration and Git revision, link to the licence and state changes. The registry entry is not a publication DOI. Do not infer identity or attempt to match records to individuals.
