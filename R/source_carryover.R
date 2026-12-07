# Public analysis, starting with original reported concentrations and actual sampling times.
# No manuscript result or coefficient table is read by this function.
source_carryover <- function(data_dir="data/source") {
  get <- function(n) read.csv(file.path(data_dir,paste0(n,".csv")),stringsAsFactors=FALSE,
    na.strings=c("","NA"))
  a <- get("melatonin_assay_source")
  s <- get("melatonin_schedule")
  qc <- get("melatonin_assay_processing")
  key <- c("person","visit","delivery","source_row","compiled_row")
  stopifnot(!anyDuplicated(a[key]),!anyDuplicated(qc[key]),!anyDuplicated(s[c("person","visit")]))
  # The only QC inputs are the documented selection of duplicate vials and the
  # exceptional clock corrections. Everything else is derived here afresh.
  d <- merge(a,qc[c(key,"exclusion_reason","clock_adjustment_hours")],by=key,all=TRUE)
  stopifnot(nrow(d)==nrow(a), nrow(d)==nrow(qc),!anyNA(d$melatonin_concentration))
  s$condition <- unname(c("10"="D","1000"="B")[as.character(s$scenario_code)])
  s$date <- as.Date(s$scheduled_date)
  s <- s[order(s$person,s$visit),]
  lag_date <- function(k) {
    old <- s[c("person","date","visit","condition")]
    old$date <- old$date+k; old$visit <- old$visit+k
    names(old)[4] <- "previous"
    join <- merge(transform(s[c("person","date","visit")],index=seq_len(nrow(s))),old,
         all.x=TRUE,by=c("person","date","visit"))
    join$previous[order(join$index)]
  }
  s$l1 <- lag_date(1L); s$l2 <- lag_date(2L)
  d <- merge(d,s[c("person","visit","date","condition","l1","l2")],by=c("person","visit"),all.x=TRUE)
  d <- d[!is.na(d$condition) & (is.na(d$exclusion_reason)|d$exclusion_reason!="duplicate_vial_not_selected"),]
  stopifnot(!anyNA(d$clock_adjustment_hours))
  d$hour <- 24*(d$source_excel_time %% 1)+d$clock_adjustment_hours
  d$sample <- as.integer(d$sample_number)
  d <- d[order(d$person,d$visit,d$sample),]
  groups <- split(d,interaction(d$person,d$visit,drop=TRUE))
  trap <- function(t,y) sum(diff(t)*(head(y,-1)+tail(y,-1))/2)
  nights <- do.call(rbind,lapply(groups,function(x) {
    stopifnot(identical(x$sample,1:10),all(diff(x$hour)>0))
    use <- x$sample %in% 7:9
    data.frame(person=x$person[1], room=as.character(x$date[1]),exp_session=x$visit[1],
      current=as.integer(x$condition[1]=="B"),lag_one=as.integer(x$l1[1]=="B"),lag_two=as.integer(x$l2[1]=="B"),
      peak=max(x$melatonin_concentration),intervention=trap(x$hour[use],x$melatonin_concentration[use]),
      full_evening=trap(x$hour,x$melatonin_concentration))
  }))
  nights$reference <- nights$person %in% nights$person[nights$current==0L & nights$peak>=2.3]
  model <- nights[complete.cases(nights[c("current","lag_one","lag_two")]),]
  fits <- fit_carryover(model)
  effects <- transform(fits$model_coefficients,ratio=exp(beta),lower=exp(beta-qnorm(.975)*se),
            upper=exp(beta+qnorm(.975)*se))
  joint <- transform(fits$model_joint,chisq=2*(interaction_loglik-additive_loglik))
  joint$p <- with(joint,pchisq(chisq,df_difference,lower.tail=FALSE))
  list(samples=d,schedule=s,evenings=nights,model_data=model,effects=effects,joint=joint)
}
