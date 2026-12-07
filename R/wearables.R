# SPDX-License-Identifier: GPL-3.0-only
# Study source records are separate CC BY data. No subject crosswalk, dates,
# participant observations or expected scientific results are embedded here.
source_wearables <- function(input_dir,output_dir,draw=TRUE) {
  dir.create(output_dir,recursive=TRUE,showWarnings=FALSE)
  rd <- function(n)utils::read.csv(file.path(input_dir,n),stringsAsFactors=FALSE)
  sc <- rd("melatonin_schedule.csv");w <- rd("wrist_epochs.csv.gz"); l <- rd("actlumus_epochs.csv.gz")
  pv <- rd("pvt_source.csv.gz");ho <- rd("wrist_overlapping_source_intervals.csv")
  sc$date <- as.Date(sc$scheduled_date)
  people <- sort(unique(sc$person))
  stopifnot(!anyDuplicated(sc[c("person","visit")]),all(w$person%in%people),all(l$person%in%people),all(ho$person%in%people))
  # Calendar-day windows identical in both devices: seven baseline days,
  # through the laboratory phase and seven follow-up days.
  days <- do.call(rbind,lapply(people,function(k){
    z <- sc[sc$person==k,];first<-min(z$date);last<-max(z$date);day<-seq(first-7,last+7,by="day")
    j<-match(day,z$date);hbt0<-unique(z$habitual_bedtime_clock);stopifnot(length(hbt0)==1)
    hbt<-as.numeric(substr(hbt0,1,2))+as.numeric(substr(hbt0,4,5))/60
    data.frame(person=k,date=day,day=seq_along(day),phase=ifelse(day<first,"Baseline",ifelse(day>last,"Follow-up","Laboratory")),
      condition=z$condition[j],hbt=ifelse(hbt==0,24,hbt))}))
  get_grid <- function(d,value) {
    minute <- substr(d$local_time,1,16); v<-d[[value]]
    stopifnot(all(is.finite(v)),all(v>=0),!anyDuplicated(d[c("recording","source_row")]))
    a<-order(d$person,minute,d$recording,d$source_row);v<-v[a]; p<-d$person[a]; minute<-minute[a]
    id<-paste0(p,"|",minute);dup<-duplicated(id)
    if(any(dup))stopifnot(all(abs(v[dup]-v[match(id[dup],id)])<1e-8))
    v<-v[!dup];p<-p[!dup];minute<-minute[!dup];dd<-substr(minute,1,10)
    b<-(as.integer(substr(minute,12,13))*60L+as.integer(substr(minute,15,16)))%/%10L
    k<-match(paste(p,dd),paste(days$person,days$date));stopifnot(!anyNA(k))
    tile<-(k-1L)*144L+b+1L;n<-tabulate(tile,nbins=nrow(days)*144L)
    sum_by<-rowsum(v,tile,reorder=FALSE); tot<-numeric(length(n));tot[as.integer(rownames(sum_by))]<-as.numeric(sum_by)
    list(n=n,mean=ifelse(n>=8,tot/pmax(1,n),NA_real_))
  }
  a<-get_grid(w,"axis1"); b<-get_grid(l,"melanopic_EDI")
  # Omitted values are missing, not zeros. A shared-monitor handover also
  # suppresses any ten-minute display bin touched by the uncertainty interval.
  minute_index<-function(x) as.numeric(as.POSIXct(x,format="%Y-%m-%dT%H:%M:%S",tz="UTC"))/60
  grid<-days[rep(seq_len(nrow(days)),each=144),]
  grid$bin<-rep(0:143,nrow(days));grid$activity<-a$mean;grid$light<-b$mean
  grid$activity_n<-a$n;grid$light_n<-b$n
  y<-as.numeric(as.POSIXct(grid$date,tz="UTC"))/60+grid$bin*10
  bad<-rep(FALSE,nrow(grid));for(i in seq_len(nrow(ho)))
    bad<-bad|(grid$person==ho$person[i]&y<=minute_index(ho$last_local[i])&y+10>minute_index(ho$first_local[i]))
  grid$activity[bad]<-NA_real_
  event<-merge(pv,sc[c("person","visit","condition")],by=c("person","visit"),all.x=TRUE)
  keep<-!is.na(event$condition)&event$condition%in%c("D","B")&is.finite(event$rt_ms)&event$rt_ms>=100&event$rt_ms<=30000&event$test%in%1:6
  z<-event[keep,];z$response_speed<-1000/z$rt_ms
  test<-stats::aggregate(response_speed~person+visit+test+condition,z,mean)
  test$hours_relative_to_bedtime<-c(-5.5,-4.5,-3.5,-2.5,-1.5,-1)[test$test]
  utils::write.csv(test,file.path(output_dir,"pvt-test-response-speed.csv"),row.names=FALSE)
  coverage<-data.frame(stream=c("Wrist activity","Personal light"),source_rows=c(nrow(w),nrow(l)),
    study_days=nrow(days),shown_ten_minute_bins=c(sum(is.finite(grid$activity)),sum(is.finite(grid$light))))
  utils::write.csv(coverage,file.path(output_dir,"wearable-coverage.csv"),row.names=FALSE)
  figures<-character()
  if(draw) {
    stopifnot(requireNamespace("ggplot2",quietly=TRUE),requireNamespace("patchwork",quietly=TRUE),
              requireNamespace("ggthemr",quietly=TRUE))
    gg<-ggplot2::ggplot; aes<-ggplot2::aes
    dev<-function(filename,width,height,units="in",res=160,bg="white",...)
      grDevices::png(filename,width=width,height=height,units=units,res=res,bg=bg,type=if(capabilities("aqua"))"quartz"else"cairo")
    yr<-sapply(grid[c("activity","light")],function(v)max(v,na.rm=TRUE))
    for(i in seq_along(people)){
      zz<-grid[grid$person==people[i],];dy<-days[days$person==people[i],]
      bright<-dy[!is.na(dy$condition)&dy$condition=="B",]
      phase<-c(Baseline="B",Laboratory="L","Follow-up"="F")
      one<-function(nm,title,colours,unit){
        p<-gg(zz,aes(x=(bin+.5)/6,y=day,fill=.data[[nm]]))+
          ggplot2::geom_tile(width=1/6,height=.96)+
          ggplot2::scale_fill_gradientn(name=unit,colours=colours,transform=scales::pseudo_log_trans(),na.value="white",limits=c(0,yr[[nm]]),
            breaks=c(0,10,100,1000,10000),labels=c("0","10","100","1k","10k"),
            guide=ggplot2::guide_colourbar(theme=ggplot2::theme(legend.key.width=grid::unit(4.5,"cm"))))+
          ggplot2::scale_x_continuous(breaks=seq(0,24,4),expand=c(0,0))+
          ggplot2::scale_y_reverse(breaks=dy$day,labels=paste0(dy$day," ",phase[dy$phase]),expand=c(.01,0))+
          ggplot2::labs(x="Local clock time (h)",y="Study day / phase",title=title)+ggplot2::theme_classic(base_family="Arial")+
          ggplot2::theme(panel.background=ggthemr::ggthemr("solarized",type="inner",set_theme=FALSE)$theme$panel.background,
            axis.text.y=ggplot2::element_text(size=7),legend.position="bottom",plot.title=ggplot2::element_text(size=11))
        if(nrow(bright))p<-p+ggplot2::geom_rect(data=bright,aes(xmin=hbt-2.5,xmax=hbt-1,ymin=day-.48,ymax=day+.48),inherit.aes=FALSE,fill=NA,colour="#b58900",linewidth=.4)
        p
      }
      g<-patchwork::wrap_plots(one("activity",expression(bold(A)~"Wrist activity"),c("#fdf6e3","#8bc4d7","#268bd2","#073642"),"Axis-1 counts/min"),
        one("light",expression(bold(B)~"Personal light"),c("#fdf6e3","#ffe08a","#ffbd3d","#cb4b16","#8c2b16"),"Melanopic EDI (lx)"),nrow=1)+
        patchwork::plot_annotation(title="Activity and light across study days",caption="B: baseline, L: laboratory, F: follow-up. Gold: scheduled bright interval. White: unavailable or ambiguous. Recorded signal does not establish wear.")
      name<-file.path(output_dir,paste0("figS",9+i,".png"))
      ggplot2::ggsave(name,g,width=9,height=6.6,units="in",device=dev,dpi=160,bg="white")
      figures<-c(figures,name)
    }
  }
  invisible(list(coverage=coverage,figures=figures,pvt=test,grid=grid))
}
if(sys.nframe()==0L) {
  args<-commandArgs(trailingOnly=TRUE)
  if(length(args)!=2)stop("Usage: Rscript --vanilla wearables.R source-data output-directory")
  invisible(source_wearables(args[1],args[2]));cat("Wearable and PVT outputs rebuilt from source observations.\n")
}
