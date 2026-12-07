# Optional empirical re-fit from a locally supplied, prepared evening-level table.
# No substitute observations are generated. Do not share participant inputs.
fit_carryover <- function(d) {
  cols <- c("person", "room", "exp_session", "current", "lag_one", "lag_two", "intervention", "reference")
  stopifnot(all(cols %in% names(d)))
  d <- d[cols]
  stopifnot(nrow(d)>0, !anyNA(d), !anyDuplicated(d[c("person","exp_session")]),
            all(nzchar(as.character(d$person))), all(nzchar(as.character(d$room))),
            all(is.finite(d$intervention) & d$intervention>0),
            all(d$exp_session >= 3 & d$exp_session == floor(d$exp_session)),
            all(vapply(d[c("current","lag_one","lag_two")],function(v) all(v %in% 0:1),logical(1))),
            all(d$reference %in% c(TRUE,FALSE)), length(unique(d$reference))==2L,
            all(vapply(split(d$reference,d$person),function(x) length(unique(x))==1L,logical(1))),
            requireNamespace("lme4", quietly=TRUE))
  d$person <- factor(d$person)
  d$room <- factor(d$room)
  sets <- rbind(expand.grid(population=c("reference","all"),adjustment=c("original","visit"),
                            covariance="person",stringsAsFactors=FALSE),
                data.frame(population=c("reference","all"),adjustment="visit",covariance="person_room"))
  coef_out <- lik_out <- list()
  for (i in seq_len(nrow(sets))) {
    k <- sets[i,]
    z <- droplevels(if (k$population=="reference") d[d$reference==TRUE,] else d)
    random <- if (k$covariance=="person") "(1|person)" else "(1|person)+(1|room)"
    visit <- if (k$adjustment=="visit") "+exp_session" else ""
    rhs <- c(acute="current+exp_session", lag1=paste0("current+lag_one",visit),
             lag2=paste0("current+lag_one+lag_two",visit),
             interaction=paste0("current*(lag_one+lag_two)",visit))
    fits <- lapply(rhs, function(x) lme4::glmer(as.formula(paste("intervention~",x,"+",random)),
                                               data=z,family=Gamma("log")))
    stopifnot(all(vapply(fits,stats::nobs,integer(1))==nrow(z)),
              identical(rownames(stats::model.frame(fits$lag2)),rownames(stats::model.frame(fits$interaction))))
    rows <- cbind(k, people=nlevels(z$person), evenings=nrow(z), room_evenings=nlevels(z$room))
    terms <- list(acute="current",lag1="lag_one",lag2="lag_two",
                  interaction=c("current:lag_one","current:lag_two"))
    for (m in names(terms)) {
      b <- stats::coef(summary(fits[[m]]))[terms[[m]],,drop=FALSE]
      coef_out[[length(coef_out)+1L]] <- data.frame(rows[rep(1L,nrow(b)),],model=m,
        term=rownames(b),beta=unname(b[,1]),se=unname(b[,2]),row.names=NULL)
    }
    ll0 <- logLik(fits$lag2); ll1 <- logLik(fits$interaction)
    lik_out[[i]] <- data.frame(rows,additive_loglik=as.numeric(ll0),interaction_loglik=as.numeric(ll1),
                               df_difference=as.integer(attr(ll1,"df")-attr(ll0,"df")))
  }
  list(model_coefficients=do.call(rbind,coef_out),model_joint=do.call(rbind,lik_out))
}

if (sys.nframe()==0L) {
  args <- commandArgs(trailingOnly=TRUE)
  if (length(args)!=2L) stop("Usage: Rscript --vanilla analysis/fit_models.R local-evenings.csv output-directory")
  ans <- fit_carryover(read.csv(args[1],stringsAsFactors=FALSE))
  dir.create(args[2], recursive=TRUE, showWarnings=FALSE)
  for(n in names(ans)) write.csv(ans[[n]],file.path(args[2],paste0(n,".csv")),row.names=FALSE)
}
