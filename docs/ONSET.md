# Re-estimate melatonin onset from the assay measurements

`onset.R` starts with all valid evening saliva profiles for all completers. It does not import fitted onset estimates. Its source inputs are `melatonin_assay_source.csv`, `melatonin_assay_processing.csv` and `melatonin_schedule.csv` in the input directory. See the accompanying source dictionary for selection and clock corrections. These data are not contained in this code file.

Use the study's locked R library, including **dlmoR 0.2.0, Git SHA `9ab5c3688bd99cff145732385e150d3cb546f37e`**. The script refuses to run on a different dlmoR commit. From the project root:

```sh
Rscript --vanilla R/onset.R data/source /path/to/new-results 4
```

The output directory must be empty. Use 1–8 workers; Windows uses a serial loop. This is a fresh fine-grid fit to every ten-sample profile, including flat profiles; a full run can take several minutes or longer. The threshold is 2.3 pg/mL. A failure to estimate onset is preserved as missing, not replaced with the first/last sample time. The three follow-up models use the local onset time on **current dim evenings**.

The program reads the raw Excel time fraction, applies only the adjudicated offset, and uses the dated exposure schedule, not the collection date in the assay worksheet. It constructs sample instants in Europe/Berlin; dlmoR's fine-grid UTC clock is converted explicitly back to local civil time. The outcome is expressed in minutes relative to the person's habitual bedtime using the signed shortest clock difference. A prior evening is eligible only when its date and its visit index are both adjacent to the current dim evening. The optional contrast involving the prior measured AUC uses the prior night's recorded-time AUC, not whether that night's onset was estimable.

Concentration cells are read first as character and then using `readr::parse_double` to match the original `readxl` workbook reader. This matters for the fine-grid optimizer, not the precision of the assay: two legal conversions of one source decimal differed by 1.11 × 10⁻¹⁶ pg/mL, shifting a fitted bright-evening onset by nine minutes, with no change to any current-dim comparison. A four-way verification held the clock fixed while varying the concentration parser, and vice versa. The reported lab value itself was not changed.

With the specified parser, a fresh fit from the released measurements reproduced all 95 evening-level decisions about whether onset could be estimated, all 68 estimable onset times (both local and UTC), and the estimates, confidence intervals and p values for all three next-dim-evening models.

Outputs: `onset_profiles.csv` (individual timestamps and estimability), `onset_coverage.csv` (condition counts), `onset_adjacent_people.csv` (condition pairs and within-person means), and `onset_adjacent_models.csv` (session-adjusted estimates with CR2/Satterthwaite intervals). The DLMO contrast compares bright→dim with dim→dim. It is not a phase shift measured against two dim-light baselines. Output files include sensitive individual observations; use the relevant access conditions for the input records.
