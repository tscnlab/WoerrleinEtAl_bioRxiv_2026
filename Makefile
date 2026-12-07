PYTHON ?= python3
RSCRIPT ?= Rscript
QUARTO ?= quarto
PUBLIC_R_LIB ?= $(shell $(RSCRIPT) --vanilla -e 'cat(renv::paths$$library(project = getwd()))')

PAPER_LOCALE ?= $(shell if test "$$(uname -s)" = Darwin; then echo en_US.UTF-8; else echo C.UTF-8; fi)
export LANG := $(PAPER_LOCALE)
export LC_ALL := $(PAPER_LOCALE)
.PHONY: all verify results restore spectra check-spectra report refit-report source-records onset
all: verify source-records

verify:
	$(PYTHON) tools/verify.py
	$(PYTHON) tools/audit_source.py

source-records:
	R_LIBS_USER="$(PUBLIC_R_LIB)" $(QUARTO) render source-records.qmd --to all --execute-dir "$(CURDIR)"
	cp outputs/html/source-records.html source-records.html
	cp outputs/html/source-records.pdf source-records.pdf

onset:
	@mkdir -p outputs/onset-runs
	@run_dir=$$(mktemp -d outputs/onset-runs/run.XXXXXX) && \
	R_LIBS_USER="$(PUBLIC_R_LIB)" $(RSCRIPT) --vanilla R/onset.R data/source "$$run_dir" 2 && echo "New onset tables: $$run_dir"

results:
	$(RSCRIPT) --vanilla analysis/reproduce.R

restore:
	$(RSCRIPT) --vanilla -e 'if (!requireNamespace("renv", quietly=TRUE) || as.character(packageVersion("renv")) != "1.2.4") stop("Install renv 1.2.4 first; see README.md.") ; renv::restore(project=".", prompt=FALSE)'

spectra:
	R_LIBS_USER="$(PUBLIC_R_LIB)" $(QUARTO) render code/JETI_Spectral_Characterization.qmd --to all --execute-dir "$(CURDIR)"

check-spectra:
	$(PYTHON) tools/verify.py --spectra

report:
	@test -z "$(strip $(OBSERVATIONS))" || (echo 'Private input is not allowed for make report; use make refit-report.' >&2; exit 2)
	R_LIBS_USER="$(PUBLIC_R_LIB)" $(QUARTO) render report.qmd --to html --execute-dir "$(CURDIR)"
	$(PYTHON) tools/check_report.py --finalize outputs/html/report.html report.html

refit-report: export PUBLIC_R_LIB := $(PUBLIC_R_LIB)
refit-report: export QUARTO := $(QUARTO)
refit-report: export OBSERVATIONS := $(OBSERVATIONS)
refit-report:
	@$(PYTHON) tools/refit_report.py
