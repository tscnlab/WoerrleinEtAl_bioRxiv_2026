# GPL-3.0-only. Rebuild physiological profiles and condition contrasts from
# exported native glucose and temperature readings. No pre-computed outcomes.
source_physiology <- function(data_dir="data") {
  get <- function(name) utils::read.csv(file.path(data_dir,name),stringsAsFactors=FALSE,check.names=FALSE)
  sc <- get("melatonin_schedule.csv")
  stopifnot(!anyDuplicated(sc[c("person","visit")]))
  sc$bedsec <- as.numeric(as.difftime(sc$habitual_bedtime_clock,format="%H:%M:%S",units="secs"))
  sc$bedsec[sc$bedsec==0]<-86400
  # Source dates are original wall-clock coordinates. UTC as a neutral clock
  # preserves the printed hour without translating the local export to UTC.
  stamp <- function(s, fmt="%Y-%m-%dT%H:%M:%S") as.numeric(as.POSIXct(s,format=fmt,tz="UTC"))
  sc$bed <- stamp(paste0(sc$scheduled_date,"T00:00:00"))+sc$bedsec
  cgm <- get("glucose_source.csv.gz")
  cgm <- cgm[cgm$record_type==0 & is.finite(cgm$historic_glucose_mg_dl),]
  cg <- aggregate(historic_glucose_mg_dl ~ person+local_time,cgm,function(x){
    if(length(unique(x))!=1)stop("Discordant CGM duplicate");x[1]})
  cg$scheduled_date <- substr(cg$local_time,1,10)
  cg <- merge(cg,sc,by=c("person","scheduled_date"))
  cg$when <- stamp(cg$local_time);cg$value<-cg$historic_glucose_mg_dl
  # Use original evening-only extraction used by the paper. Three cohorts
  # ended at HBT minus 30 min (inclusive by clock minute); the 23:30 HBT
  # cohort's native CGM extraction included the remainder of the 23:00 hour.
  clock_minute <- floor(cg$when/60)*60
  cg <- cg[clock_minute>=cg$bed-5.5*3600 &
           clock_minute<=cg$bed-.5*3600+ifelse(cg$bedsec==23.5*3600,59*60,0),]
  z <- get("skin_temperature_source.csv.gz")
  z$minute <- floor((stamp(z$local_time)+30)/60)*60
  # No averaging of different original readings at the same clock minute.
  # The original worksheet merged the two sites on their rounded minutes.
  a <- z[z$site=="ankle",c("person","visit","minute","temperature_c")]
  n <- z[z$site=="neck",c("person","visit","minute","temperature_c")]
  sk <- merge(merge(a,n,by=c("person","visit","minute"),suffixes=c("_ankle","_neck")),sc,by=c("person","visit"))
  sk$value <- sk$temperature_c_ankle-sk$temperature_c_neck; sk$when<-sk$minute
  obs <- merge(get("core_temperature_source.csv.gz"),get("core_temperature_processing.csv"),by=c("person","visit"))
  bad <- obs$clock_rule=="ingestion_reconstruction"; mdy<-obs$date_order=="MDY"
  obs$when <- NA_real_
  for(md in c(TRUE,FALSE)){
    use<-!bad & mdy==md
    obs$when[use]<-stamp(paste(obs$recorded_date[use],obs$recorded_time[use]),
                         if(md) "%m/%d/%Y %H:%M:%S" else "%d/%m/%Y %H:%M:%S")
  }
  ig0<-stamp(paste0(obs$scheduled_date[bad],"T",obs$ingestion_clock[bad]))
  obs$when[bad] <- round(ig0/60)*60+(obs$source_row[bad]-obs$ingestion_source_row[bad])*60
  ct<-merge(obs,sc,by=c("person","visit","scheduled_date"));ct$value<-ct$temperature_c
  bin <- function(z,measure) {
    h <- (z$when-z$bed)/3600; z$bin<-round(h*2)/2
    use<-is.finite(h) & is.finite(z$value) & z$condition %in% c("B","D") &
      h>= -5.75 & h<= -.25 & z$bin>= -5.5 & z$bin<= -.5
    x <- aggregate(value~person+visit+condition+bin,z[use,],mean)
    x$outcome <- measure; x
  }
  events<-rbind(bin(cg,"cgm"),bin(sk,"dpg"),bin(ct,"cbt"))
  events$phase <- ifelse(events$bin<=-3,"Pre-exposure",ifelse(events$bin<=-1.5,"Intervention","Recovery"))
  agg <- aggregate(value~person+visit+condition+outcome+phase,events,mean)
  cr2 <- function(z) {
    z$bright <- as.integer(z$condition=="B"); z$person <- factor(z$person)
    fit<-stats::lm(value~bright+visit+person,z)
    test<-clubSandwich::coef_test(fit,vcov="CR2",cluster=z$person,test="Satterthwaite")
    t<-test[test$Coef=="bright",]
    ci <- t$beta+c(-1,1)*qt(.975,t$df_Satt)*t$SE
    data.frame(estimate=unname(t$beta),std_error=unname(t$SE),df=unname(t$df_Satt),
               conf_low=ci[1],conf_high=ci[2],p_value=t$p_Satt,
               observations=nrow(z),participants=nlevels(z$person))
  }
  by_group<-function(z,key){
    do.call(rbind,unname(lapply(split(z,interaction(z$outcome,z[[key]],drop=TRUE)), function(g)
      cbind(g[1,c("outcome",key)],cr2(g)))))
  }
  time<-by_group(events,"bin");time$p_bh<-ave(time$p_value,time$outcome,FUN=function(x)p.adjust(x,method="BH"))
  phase<-by_group(agg,"phase")
  # The original BH family contains six outcomes × three phases; do not
  # label p-values adjusted across this three-outcome subset as the original.
  profiles<-aggregate(value~person+condition+outcome+bin,events,mean)
  groups<-do.call(rbind,unname(lapply(split(profiles,interaction(profiles$outcome,profiles$condition,profiles$bin,drop=TRUE)),function(g){
    cbind(g[1,c("outcome","condition","bin")],n=nrow(g),mean=mean(g$value),sem=sd(g$value)/sqrt(nrow(g)))
  })))
  list(events=events,profiles=groups,timepoints=time,phases=phase)
}
