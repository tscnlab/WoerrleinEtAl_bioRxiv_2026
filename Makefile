PYTHON ?= python3
RSCRIPT ?= Rscript
QUARTO ?= quarto
PUBLIC_R_LIB ?= $(shell $(RSCRIPT) --vanilla -e 'cat(renv::paths$$library(project = getwd()))')

.PHONY: all verify results restore spectra check-spectra report refit-report
all: verify results spectra check-spectra report

verify:
	$(PYTHON) tools/verify.py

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
