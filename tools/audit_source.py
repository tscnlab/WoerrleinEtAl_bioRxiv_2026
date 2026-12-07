#!/usr/bin/env python3
"""Verify exact allowed columns and typed values in every disclosed source row.

Python 3 standard library. The audit is an explicit schema/lineage check; it
does not claim that linked health records are anonymous or adjudicate consent.
"""
import csv, gzip, hashlib, json, math, re, sys
from pathlib import Path
from collections import Counter

d=Path(__file__).resolve().parents[1]/"data/source"
schema={
"in_session_link.csv":"person source_file source_row verified_by visit source_occasion analysis_time assigned_occasion occasion_corrected visit_basis",
"diary_link.csv":"person source_file source_row verified_by analysis_time expected_bed_min expected_wake_min",
"melatonin_assay_source.csv":"person visit delivery source_row compiled_row sample_number collection_date source_time source_excel_time ootf_date melatonin_concentration melatonin_repetitions repeat_field_available",
"melatonin_assay_processing.csv":"person visit delivery source_row compiled_row analysis_included exclusion_reason condition lag1 lag2 sample_num analysis_time_hours clock_adjustment_hours",
"melatonin_schedule.csv":"person visit scheduled_date scenario_code condition habitual_bedtime_clock metadata_row lag1 lag2",
"wrist_epochs.csv.gz":"person recording source_row local_time axis1 axis2 axis3 steps lux inclineOff inclineStanding inclineSitting inclineLying",
"wrist_capsense.csv.gz":"person recording source_row local_time signal reference state bursts",
"actlumus_epochs.csv.gz":"person recording source_row local_time event temperature orientation PIM PIMn TAT TATn ZCM ZCMn light ir_light cap_sens_1 cap_sens_2 F1 F2 F3 F4 F5 F6 F7 F8 melanopic_EDI clear state",
"wrist_overlapping_source_intervals.csv":"person first_local last_local reason",
"pvt_source.csv.gz":"person visit test test_file_time source_line trial rt_ms elapsed_sec",
"glucose_source.csv.gz":"person source_row local_time record_type historic_glucose_mg_dl scan_glucose_mg_dl",
"skin_temperature_source.csv.gz":"person visit site source_row local_time temperature_c",
"core_temperature_source.csv.gz":"person visit source_row instrument_sample recorded_date recorded_time temperature_c status",
"core_temperature_processing.csv":"person visit scheduled_date selection_rule date_order clock_rule ingestion_clock ingestion_source_row window_start window_end",
"climate-source.csv.gz":"source_file source_row Datetime UNIX tg tdb rh co2 iaq_index iaq_acc",
"insession_surveys-source.csv.gz":"source_file source_row person exp_session exp_session2 start_time session_surveys_timestamp session_surveys_complete kss_response light_rating session_thermal_2 panas_upset panas_host panas_alert panas_ashmd panas_insprd panas_nervs panas_determd panas_attent panas_afraid panas_active symp_discomfort symp_headache symp_blur_vis symp_double_vis symp_eye_strain symp_eye_burn symp_eye_water symp_light_sens symp_nausea",
"sleep_questionnaires-source.csv.gz":"source_file source_row person date start_time_form sleep_diary_timestamp completed_datetime sleep_diary_complete sd_time_intobed sd_time_trysleep sd_time_finalawake sd_time_outbed sd_mins_fallasleep sd_total_awakenings sd_sleepquality_rating sd_rested_rating"}
choice={"delivery":{"D1","D2"},"exclusion_reason":{"duplicate_vial_not_selected","invalid_exposure"},
 "verified_by":{"response_vec_time_le_10m","response_vec_time_le_2s"},"visit_basis":{"source_label_and_date","dated_schedule"},
 "condition":{"D","B"},"lag1":{"D","B"},"lag2":{"D","B"},"scenario_code":{"10","1000","XX"},
 "status":{"unmarked","synchronized","missing"},"reason":{"simultaneous_different_monitors"},
 "date_order":{"MDY","DMY"},"clock_rule":{"recorded","ingestion_reconstruction"},
 "selection_rule":{"metadata_match","documented_correction"},"site":{"neck","ankle"}}
number=r"[+-]?(?:\d+(?:\.\d*)?|\.\d+)(?:[eE][+-]?\d+)?"
date=r"\d{4}-\d{2}-\d{2}";time=r"\d{2}:\d{2}:\d{2}";iso=date+"T"+time+r"(?:\.\d{1,7})?"
fixed={"person":r"S[0-9a-f]{8}","recording":r"[LW]\d{3}","source_file":r"F\d\d","sample_number":r"(?:[1-9]|10)b?",
 "collection_date":date,"ootf_date":date,"scheduled_date":date,"recorded_date":r"\d\d/\d\d/\d{4}",
 "local_time":iso,"first_local":iso,"last_local":iso,"test_file_time":iso,"analysis_time":iso,
 **{k:time for k in ("habitual_bedtime_clock","recorded_time","ingestion_clock","window_start","window_end")},
 "source_time":r"(?:"+iso+"|"+time+r")"}
allowed_blank=set("melatonin_repetitions exclusion_reason condition lag1 lag2 sample_num analysis_time_hours clock_adjustment_hours temperature_c ingestion_clock ingestion_source_row historic_glucose_mg_dl scan_glucose_mg_dl".split())
for name in ("insession_surveys-source.csv.gz","sleep_questionnaires-source.csv.gz"):
    allowed_blank.update(schema[name].split()[3:])
with(d/"melatonin_schedule.csv").open()as f:people={r["person"] for r in csv.DictReader(f)}
if len(people)!=9 or not all(re.fullmatch(fixed["person"],x)for x in people):raise ValueError("Invalid study alias vocabulary")
if set(p.name for p in d.iterdir())!=set(schema):raise ValueError("Unexpected or missing file in data/source")
if d.is_symlink():raise ValueError("No linked input directory allowed")
for name,fields in schema.items():
    p=d/name
    if p.is_symlink()or not p.is_file():raise ValueError("Unexpected input type: "+name)
    if p.suffix==".gz":
        with p.open("rb")as f:
            hd=f.read(10)
            if hd!=b"\x1f\x8b\x08\x00\x00\x00\x00\x00\x02\xff":raise ValueError("Gzip metadata changed: "+name)
    with (gzip.open(p,"rt",encoding="utf-8",newline="")if p.suffix==".gz"else p.open(encoding="utf-8",newline=""))as f:
        rows=csv.reader(f);fields=fields.split()
        if next(rows)!=fields:raise ValueError("Changed source schema: "+name)
        tests=[]
        for field in fields:
            pattern=re.compile(fixed.get(field,number))
            tests.append((field,pattern.fullmatch,choice.get(field),field in allowed_blank))
        total=0
        for ix,row in enumerate(rows,2):
            if len(row)!=len(fields):raise ValueError(f"{name} row {ix}: width")
            for (field,match,en,optional),val in zip(tests,row):
                if optional and val=="":continue
                if field in ("session_surveys_timestamp","sleep_diary_timestamp") and val=="[not completed]":continue
                if en is not None: good=val in en
                elif field=="person": good=val in people
                else:good=match(val)
                if not good:raise ValueError(f"{name} row {ix}: unexpected type/level for {field}")
            total+=1
        if not total:raise ValueError("Empty file: "+name)
    print(f"{name}: {total:,} rows, {len(fields)} defined fields.")
print("Verified exact allowed files, headers, alias vocabulary, per-cell types, categories and compressed metadata.")
