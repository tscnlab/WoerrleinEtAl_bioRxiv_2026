# GPL-3.0-only: direct numeric measurements; no item response is imputed.
source_forms <- function(data_dir="data"){
  rd<-function(f)read.csv(file.path(data_dir,f),stringsAsFactors=FALSE,check.names=FALSE)
  sc<-rd("melatonin_schedule.csv");sc<-sc[sc$condition%in%c("D","B"),]
  sc$bright<-as.integer(sc$condition=="B")
  original <- function(stem,ledger){
    a<-rd(paste0(stem,"-source.csv.gz"));b<-rd(ledger);k<-c("person","source_file","source_row")
    stopifnot(!anyDuplicated(a[k]),!anyDuplicated(b[k]));v<-merge(a,b,by=k)
    stopifnot(nrow(v)==nrow(b));v
  }
  x<-merge(original("insession_surveys","in_session_link.csv"),sc,by=c("person","visit"))
  stopifnot(!anyDuplicated(x[c("person","visit","assigned_occasion")]))
  numeric_time<-function(z) as.numeric(as.difftime(z,format="%H:%M:%S",units="mins"))
  avg<-function(v) rowMeans(x[v],na.rm=TRUE)
  vals<-list(positive_affect=avg(c("panas_alert","panas_insprd","panas_determd","panas_attent","panas_active")),
    negative_affect=avg(c("panas_upset","panas_host","panas_ashmd","panas_nervs","panas_afraid")),
    symptom_burden=avg(grep("^symp_",names(x),value=TRUE)),light_comfort=x$light_rating,thermal_comfort=x$session_thermal_2)
  estimate<-function(d,what){
    d<-d[is.finite(d$v),];d$person<-factor(d$person);f<-lm(v~bright+visit+person,d)
    a<-clubSandwich::coef_test(f,vcov="CR2",cluster=d$person,test="Satterthwaite")
    y<-a[a$Coef=="bright",];half<-qt(.975,y$df_Satt)*y$SE
    data.frame(outcome=what,estimate=y$beta,se=y$SE,lower=y$beta-half,upper=y$beta+half,
         p=y$p_Satt,n=nrow(d),people=nlevels(d$person))
  }
  phase_fit<-function(var){
    u<-data.frame(x[c("person","visit","bright")],slot=x$assigned_occasion,v=vals[[var]])
    u$phase<-ifelse(u$slot %in% 4:6,"pre",ifelse(u$slot%in%7:9,"exposure",NA))
    z<-aggregate(v~person+visit+bright+phase,u,mean,na.action=na.omit)
    a<-merge(subset(z,phase=="pre"),subset(z,phase=="exposure"),by=c("person","visit","bright"))
    a$v<-a$v.y-a$v.x;estimate(a,var)
  }
  t<-do.call(rbind,lapply(names(vals),phase_fit))
  t$q<-p.adjust(t$p,"BH")
  diary<-original("sleep_questionnaires","diary_link.csv");diary<-diary[diary$sleep_diary_complete==2,]
  diary$wake_date<-substr(diary$analysis_time,1,10)
  diary<-diary[order(diary$person,diary$wake_date,diary$analysis_time),]
  diary<-diary[!duplicated(diary[c("person","wake_date")]),]
  sc$wake_date<-as.character(as.Date(sc$scheduled_date)+1L)
  di<-merge(diary,sc,by=c("person","wake_date"))
  mintime<-function(z) round((as.numeric(z)%%1)*1440)
  dif<-function(a,b)((a-b+720)%%1440)-720
  vals<-list(bedtime_deviation_min=dif(mintime(di$sd_time_trysleep),di$expected_bed_min),
      wake_deviation_min=dif(mintime(di$sd_time_finalawake),di$expected_wake_min),
      time_in_bed_h=((mintime(di$sd_time_outbed)-mintime(di$sd_time_intobed))%%1440)/60,
      sleep_onset_latency_min=di$sd_mins_fallasleep,awakenings=di$sd_total_awakenings,
      sleep_quality=di$sd_sleepquality_rating,restedness=di$sd_rested_rating)
  vals$time_in_bed_h[vals$time_in_bed_h<2 | vals$time_in_bed_h>16]<-NA
  td<-do.call(rbind,lapply(names(vals),function(k){di$v<-vals[[k]];estimate(di,k)}))
  td$q<-p.adjust(td$p,"BH")
  ks<-data.frame(x[c("person","visit","bright","assigned_occasion")],v=x$kss_response)
  kss<-aggregate(v~person+visit+bright,ks[ks$assigned_occasion%in%7:9,],mean)
  list(ratings=t,diary=td,kss_intervention=estimate(kss,"kss"),ratings_rows=nrow(x),
       kss_timepoints=do.call(rbind,lapply(split(ks,ks$assigned_occasion),function(k)cbind(slot=k$assigned_occasion[1],estimate(k,"kss")))))
}
