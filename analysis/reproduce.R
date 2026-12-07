# Public aggregate reproduction, using only the CSVs shipped with this script.
# Run from anywhere. No packages, network, participant data or cached objects.
opt <- grep("^--file=",commandArgs(FALSE),value=TRUE)
if (length(opt)!=1L) stop("Run as: Rscript --vanilla analysis/reproduce.R")
base <- dirname(normalizePath(sub("^--file=","",opt)))
get_table <- function(n) read.csv(file.path(base,"data",paste0(n,".csv")),stringsAsFactors=FALSE)
co <- get_table("model_coefficients")
jt <- get_table("model_joint")
pairs <- get_table("pair_moments")
seqs <- get_table("sequence_counts")
other <- get_table("all_completer_comparison")
stopifnot(nrow(co)==15L,nrow(jt)==3L,all(co$people==8L),all(co$population=="reference"),
  all(jt$population=="reference"),all(jt$people==8L),all(jt$df_difference==2L),
  all(is.finite(co$beta)),all(is.finite(co$se) & co$se>0),
  !anyDuplicated(co[c("adjustment","covariance","model","term")]),nrow(other)==3L)
# Derive effect ratios, nominal Wald CIs and reduction estimates from fixed
# effects, not by reading the reported confidence limits or p values.
z <- qnorm(.975)
co$ratio <- exp(co$beta)
co$lower <- exp(co$beta-z*co$se); co$upper <- exp(co$beta+z*co$se)
co$p_nominal <- 2*pnorm(-abs(co$beta/co$se))
co$percent_reduction <- ifelse(co$model=="acute",100*(1-co$ratio),NA_real_)
co$reduction_lower <- ifelse(co$model=="acute",100*(1-co$upper),NA_real_)
co$reduction_upper <- ifelse(co$model=="acute",100*(1-co$lower),NA_real_)
# The additive and interaction fits used the very same eligible evenings.
jt$chisq <- with(jt,2*(interaction_loglik-additive_loglik))
jt$p <- with(jt,pchisq(chisq,df_difference,lower.tail=FALSE))

pair_out <- pairs[c("window","people","pairs","draws")]
pair_out$condition_mean_suppression <- 100*(1-pairs$sum_mean_auc_ratios/pairs$people)
pair_out$expected_single_pair_mean <- 100*(1-pairs$sum_mean_pair_ratios/pairs$people)
pair_out$fraction_negative <- pairs$draws_below_zero/pairs$draws
for (i in seq_along(c(.025,.5,.975))) {
  label <- c("p025","p500","p975")[i]
  idx <- 1+(pairs$draws-1)*c(.025,.5,.975)[i]; f <- idx-floor(idx)
  pair_out[[label]] <- (1-f)*pairs[[paste0(label,"_floor")]]+f*pairs[[paste0(label,"_ceiling")]]
}
coverage <- aggregate(windows~length,seqs,sum)
coverage$distinct_types <- as.integer(table(seqs$length)[as.character(coverage$length)])
coverage$all_types_in_every_person <- vapply(coverage$length,function(n) all(seqs$people[seqs$length==n]==8L),logical(1))

# Sentinel checks against the paper's published *rounded* quantities; they
# are checks only, not inputs to any calculation above.
main <- subset(co,adjustment=="visit" & covariance=="person")
a <- subset(main,model=="acute")
stopifnot(identical(coverage$windows,c(76L,67L)),identical(coverage$distinct_types,c(4L,8L)),
  all(coverage$all_types_in_every_person), identical(seqs$sequence[seqs$length==3L & seqs$windows>8L],"DDB"),
  nrow(a)==1L,round(a$percent_reduction,1)==71.5,round(a$reduction_lower,1)==58.3,
  round(a$reduction_upper,1)==80.5,all(round(main$ratio,2)==c(.28,.95,.90,.88,2.33)),
  round(subset(jt,adjustment=="visit" & covariance=="person")$p,3)==.090,
  all(round(pair_out$p025,1)==c(-51.5,22.3)),all(round(pair_out$p500,1)==c(51.6,48.2)),
  all(round(pair_out$p975,1)==c(81.8,68.1)),all(round(pair_out$condition_mean_suppression,1)==c(70.6,57.4)))
cat("Recomputed from public aggregate data (no participant model refit):\n")
print(coverage,row.names=FALSE)
print(co[c("adjustment","covariance","model","term","ratio","lower","upper","percent_reduction")],digits=4,row.names=FALSE)
print(jt[c("adjustment","covariance","chisq","df_difference","p")],digits=4,row.names=FALSE)
print(pair_out,digits=4,row.names=FALSE)
cat("\nNine-completer sensitivity comparisons (previously fitted; unchanged at manuscript precision):\n")
print(other,row.names=FALSE)
args <- commandArgs(trailingOnly=TRUE)
if(length(args)>1L) stop("Optional argument: output-directory")
if(length(args)==1L) {
  dir.create(args[1],recursive=TRUE,showWarnings=FALSE)
  tables <- list(model_contrasts=co,interaction_tests=jt,pair_comparison=pair_out,sequence_coverage=coverage)
  for(n in names(tables)) write.csv(tables[[n]],file.path(args[1],paste0(n,".csv")),row.names=FALSE)
}
