# SPDX-License-Identifier: GPL-3.0-only
# Re-estimate *every* salivary melatonin onset with pinned dlmoR. No historical
# onset table, fit object or specimen cache is read. No dates or study IDs in code.
source_onset <- function(input_dir,output_dir,workers=2L) {
  expected_sha<-"9ab5c3688bd99cff145732385e150d3cb546f37e"
  stopifnot(identical(as.character(utils::packageVersion("dlmoR")),"0.2.0"),
            identical(utils::packageDescription("dlmoR")$RemoteSha,expected_sha))
  input_dir<-normalizePath(input_dir,mustWork=TRUE)
  dir.create(output_dir,recursive=TRUE,showWarnings=FALSE,mode="0700")
  output_dir<-normalizePath(output_dir,mustWork=TRUE)
  stopifnot(output_dir!=input_dir,length(list.files(output_dir,all.files=TRUE,no..=TRUE))==0L,
    is.finite(workers),workers>=1L,workers<=8L)
  oldmask<-Sys.umask("0077");on.exit(Sys.umask(oldmask),add=TRUE)
  r<-function(s)read.csv(file.path(input_dir,paste0(s,".csv")),stringsAsFactors=FALSE,na.strings=c("","NA"))
  raw<-read.csv(file.path(input_dir,"melatonin_assay_source.csv"),stringsAsFactors=FALSE,
    na.strings=c("","NA"),colClasses=c(melatonin_concentration="character"))
  # readr's decimal parser matches readxl on all source concentration cells.
  # Base R's parser differs by one binary digit on some cells; the fine-grid
  # optimizer can select another point when fits are numerically tied.
  raw$melatonin_concentration<-readr::parse_double(raw$melatonin_concentration)
  qc<-r("melatonin_assay_processing");sc<-r("melatonin_schedule")
  keys<-c("person","visit","delivery","source_row","compiled_row")
  stopifnot(!anyDuplicated(raw[keys]),!anyDuplicated(qc[keys]),!anyDuplicated(sc[c("person","visit")]))
  joined<-merge(raw,qc,by=keys);stopifnot(nrow(joined)==nrow(raw),nrow(raw)==nrow(qc))
  valid<-subset(joined,analysis_included==1)
  # Independent reconstruction: the correction applies to clock time, not
  # to the integer part of an Excel date/time or the specimen worksheet date.
  vsec<-round((valid$source_excel_time %% 1)*86400)+3600*valid$clock_adjustment_hours
  stopifnot(all(is.finite(vsec)),all(abs(vsec-3600*valid$analysis_time_hours)<.51))
  valid$seconds<-vsec
  valid<-merge(valid,sc[c("person","visit","scheduled_date","habitual_bedtime_clock")],by=c("person","visit"))
  valid<-valid[order(valid$person,valid$visit,valid$sample_num),]
  stopifnot(nrow(valid)==sum(qc$analysis_included),all(table(valid$person,exclude=NULL)>0))
  chunks<-split(valid,interaction(valid$person,valid$visit,drop=TRUE))
  # Distinguish algorithmic nonestimability from unexpected installation/
  # numerical failures. Only these two diagnostic categories were anticipated.
  fit_one<-function(x) {
    x<-x[order(x$sample_num),]
    stopifnot(identical(as.integer(x$sample_num),1:10),all(diff(x$seconds)>0),
       length(unique(x$scheduled_date))==1L,length(unique(x$habitual_bedtime_clock))==1L)
    date<-as.Date(x$scheduled_date[1]);clock<-hms::as_hms(x$seconds)
    d<-tibble::tibble(datetime=as.POSIXct(paste(date,clock),format="%Y-%m-%d %H:%M:%S",tz="Europe/Berlin"),
      time=clock,melatonin=x$melatonin_concentration)
    stopifnot(!anyNA(d),all(is.finite(d$melatonin)))
    err<-""
    fit<-tryCatch(suppressWarnings(dlmoR::calculate_dlmo(data=d,threshold=2.3,fine_flag=TRUE)),
      error=function(e){msg<-conditionMessage(e)
        if(startsWith(msg,"No ascending segment"))err<<-"no_ascending_segment" else if(identical(msg,"result would be too long a vector"))err<<-"fine_grid_not_estimable" else stop(e)
        NULL})
    t<-if(is.null(fit)) NA_real_ else as.numeric(fit$dlmo$fine$time)
    if(is.na(t)&&err=="")stop("Unexpected missing fine-grid time")
    # dlmoR reports the fine fitted clock as UTC seconds of day. Anchor this
    # to the protocol date and explicitly convert to the IANA local timezone.
    inst<-as.POSIXct(date,tz="UTC")+t
    loc<-as.POSIXlt(inst,tz="Europe/Berlin");hours<-loc$hour+loc$min/60+loc$sec/3600
    bed<-as.numeric(hms::as_hms(x$habitual_bedtime_clock[1]))/3600
    primary<-x$sample_num%in%7:9;tm<-x$seconds[primary]/3600;yy<-x$melatonin_concentration[primary]
    a<-sum(diff(tm)*(head(yy,-1)+tail(yy,-1))/2)
    data.frame(person=x$person[1],visit=x$visit[1],date=as.character(date),condition=x$condition[1],lag1=x$lag1[1],lag2=x$lag2[1],
      estimable=is.finite(t),failure=err,peak=max(x$melatonin_concentration),auc=a,
      onset_utc=format(inst,format="%Y-%m-%dT%H:%M:%SZ",tz="UTC"),
      onset_local=format(inst,format="%Y-%m-%dT%H:%M:%S%z",tz="Europe/Berlin"),
      onset_local_h=hours,onset_min=60*((hours-bed+12)%%24-12),stringsAsFactors=FALSE)
  }
  # Fork workers only on supported systems. Individual fits are not cached;
  # each is run from its ten observed samples even when its peak is low.
  if(.Platform$OS.type!="windows"&&workers>1){
     forklim<-as.integer(workers)
     all<-parallel::mclapply(chunks,fit_one,mc.cores=forklim,mc.preschedule=FALSE)
  }else all<-lapply(chunks,fit_one)
  stopifnot(all(vapply(all,function(x)is.data.frame(x)&&nrow(x)==1,logical(1))))
  t<-dplyr::bind_rows(all)|>dplyr::arrange(person,visit)
  cov<-t|>dplyr::group_by(condition)|>dplyr::summarise(total=dplyr::n(),estimable=sum(estimable),
    non_estimable=total-estimable,non_estimable_peak_below_2_3=sum(!is.na(failure)&failure!="" & peak<2.3),.groups="drop")
  later<-t|>dplyr::filter(condition=="D")|>dplyr::mutate(date=as.Date(date))
  earlier<-t|>dplyr::transmute(person,date=as.Date(date)+1,visit=visit+1L,prior=condition,prior_auc=auc)
  pairs<-later|>dplyr::left_join(earlier,by=c("person","visit","date"),relationship="one-to-one")|>dplyr::filter(!is.na(prior))
  stopifnot(identical(pairs$lag1,pairs$prior))
  cd<-pairs|>dplyr::group_by(person,prior)|>dplyr::summarise(total=dplyr::n(),estimable=sum(estimable),mean_min=if(estimable)mean(onset_min,na.rm=TRUE)else NA_real_,.groups="drop")
  d<-pairs|>dplyr::filter(estimable)|>dplyr::mutate(id=factor(person),session_c=visit-mean(visit),prior_bright=as.integer(prior=="B"),log2_prior_auc=log2(prior_auc))
  est<-function(form,term,label) {
   f<-lm(form,d,na.action=na.fail);b<-as.data.frame(clubSandwich::coef_test(f,vcov="CR2",cluster=d$id,test="Satterthwaite"))
   a<-b[b$Coef==term,];crit<-qt(.975,a$df_Satt);stopifnot(nrow(a)==1,is.finite(crit))
   data.frame(model=label,term=term,observations=nobs(f),participants=nlevels(d$id),estimate_min=a$beta,
      se_min=a$SE,df=a$df_Satt,conf_low_min=a$beta-crit*a$SE,conf_high_min=a$beta+crit*a$SE,p_value=a$p_Satt)
  }
  m<-rbind(est(onset_min~prior_bright+id+session_c,"prior_bright","common trend"),
     est(onset_min~prior_bright+id*session_c,"prior_bright","individual trends"),
     est(onset_min~log2_prior_auc+prior_bright+id+session_c,"log2_prior_auc","prior measured AUC"))
  data<-list(profiles=t,coverage=cov,adjacent_people=cd,adjacent_models=m)
  for(n in names(data))write.csv(data[[n]],file.path(output_dir,paste0("onset_",n,".csv")),row.names=FALSE,na="")
  cat(sprintf("Estimated %d profiles (%d estimable); %d current-dim evenings in adjacent-visit models.\n",nrow(t),sum(t$estimable),nrow(d)))
  invisible(data)
}
if(sys.nframe()==0L) {
 args<-commandArgs(TRUE);if(length(args)<2||length(args)>3)stop("Usage: onset.R source-data empty-output-directory [1-8 workers]")
 source_onset(args[1],args[2],if(length(args)>=3)as.integer(args[3])else 2L)
}
