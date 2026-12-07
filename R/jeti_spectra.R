# Rebuild Figure S21 from the unmodified JETI archive. Spectra are never
# normalized: the input columns are W m^-2 nm^-1 (irradiance) or
# W m^-2 sr^-1 nm^-1 (radiance). Only the former enter the manuscript.
read_jeti_spectra <- function(project_root = ".") {
  archive <- file.path(project_root, "public_materials/light/20250526_jeti_data.zip")
  stopifnot(identical(digest::digest(file = archive, algo = "sha256"),
    "7c0018edb9f82ce9ab22f3373e54f277777539a79bd9b119a7c251f2fd1223d9"))
  entries <- utils::unzip(archive, list = TRUE)$Name
  paths <- sort(entries[!endsWith(entries, "/")])
  stopifnot(length(paths) == 13L, !anyDuplicated(paths),
    all(grepl("^20250526_jeti_data/[0-9]{8}_[0-9]{6}\\.csv$", paths)))
  parse <- function(path) {
    con <- unz(archive, path, open = "r")
    on.exit(close(con))
    lines <- readLines(con, warn = FALSE)
    split_at <- grep("^Wavelength \\[nm\\],", lines)
    stopifnot(length(split_at) == 1L)
    header <- read.csv(text = paste(head(lines, split_at - 1L), collapse = "\n"),
                       header = FALSE, colClasses = "character", na.strings = character())
    field <- function(key) {
      z <- header[[2L]][header[[1L]] == key]
      stopifnot(length(z) == 1L)
      z
    }
    z <- read.csv(text = paste(lines[split_at:length(lines)], collapse = "\n"),
                  check.names = FALSE, colClasses = "numeric")
    typ <- field("TYPE")
    is_irr <- identical(typ, "Irradiance")
    unit <- if (is_irr) "Spectral Irradiance [W/sqm*nm]" else "Spectral Radiance [W/sr*sqm*nm]"
    stopifnot(typ %in% c("Irradiance", "Radiance"), field("MODEL") == "SV15x1",
      identical(names(z), c("Wavelength [nm]", unit)),
      identical(z[[1]], as.numeric(380:780)), as.integer(field("Number of points")) == nrow(z),
      field("Number of datasets") == "1", all(is.finite(z[[2]])),
      field("Start Wavelength [nm]") == "380", field("End Wavelength [nm]") == "780")
    names(z) <- c("wavelength_nm", "spectral_value")
    file <- basename(path)
    lux <- if (is_irr) as.numeric(field("Illuminance [lx]")) else NA_real_
    energy <- as.numeric(field(if (is_irr) "Irradiance [W/sqm]" else "Radiance [W/sr*sqm]"))
    integrated <- sum(diff(z[[1]]) * (head(z[[2]], -1L) + tail(z[[2]], -1L)) / 2)
    weighted <- function(action) if (is_irr) LightLogR::spectral_integration(
      z, action.spectrum = action, general.weight = "auto") else NA_real_
    info <- data.frame(filename = file, date = as.character(as.Date(field("Date"), "%m/%d/%Y")),
      time_as_exported = field("Time"), model_as_exported = field("MODEL"), measurement_type = typ,
      illuminance_lx = lux, luminance_cd_m2 = if (is_irr) NA_real_ else as.numeric(field("Luminance [cd/sqm]")),
      exported_total = energy, integrated_total = integrated,
      total_unit = if (is_irr) "W m^-2" else "W m^-2 sr^-1",
      recalculated_photopic_lx = weighted("photopic"), melanopic_edi_lx = weighted("melanopic"),
      min_nm = min(z[[1]]), max_nm = max(z[[1]]), n_wavelengths = nrow(z),
      # Use the actual spectral text, not the timestamp or illuminance, to identify identical exports.
      spectral_sha256 = digest::digest(paste(lines[split_at:length(lines)], collapse = "\n"),
                                       algo = "sha256", serialize = FALSE))
    stopifnot(abs(integrated / energy - 1) < 0.0005)
    if (is_irr) stopifnot(abs(info$recalculated_photopic_lx / lux - 1) < 0.00015)
    list(info = info, data = cbind(filename = file, z))
  }
  parsed <- lapply(paths, parse)
  inventory <- do.call(rbind, lapply(parsed, "[[", "info"))
  spectral <- do.call(rbind, lapply(parsed, "[[", "data"))
  first <- match(inventory$spectral_sha256, inventory$spectral_sha256)
  inventory$representative_filename <- inventory$filename[first]
  inventory$representative <- seq_len(nrow(inventory)) == first
  # Match measured lux to the two disjoint ranges reported to the precision
  # of the room-light characterization. This is not a seat/geometry match.
  lower <- with(inventory, !is.na(illuminance_lx) & round(illuminance_lx, 1) >= 8.3 &
                        round(illuminance_lx, 1) <= 10.9)
  higher <- with(inventory, !is.na(illuminance_lx) & round(illuminance_lx) >= 796 &
                         round(illuminance_lx) <= 886)
  inventory$group <- ifelse(lower, "lower", ifelse(higher, "higher", NA_character_))
  stopifnot(nrow(inventory) == 13L, identical(lower | higher, inventory$measurement_type == "Irradiance"),
    sum(lower & inventory$representative) == 4L, sum(higher & inventory$representative) == 5L,
    sum(inventory$measurement_type == "Radiance") == 1L,
    all(inventory$date[lower | higher] == "2025-02-24"),
    identical(inventory$illuminance_lx[!inventory$representative], rep(8.56, 3)))
  list(inventory = inventory, spectral = spectral)
}

build_jeti_spectra <- function(project_root = ".") {
  parsed <- read_jeti_spectra(project_root)
  inv <- parsed$inventory
  src <- new.env(parent = environment())
  sys.source(file.path(project_root, "R/theme_solarized.R"), envir = src)
  panel_area <- ggthemr::ggthemr("solarized", type = "inner", set_theme = FALSE)$theme$panel.background
  data <- merge(parsed$spectral, inv[inv$representative & !is.na(inv$group),
    c("filename", "group", "illuminance_lx")], by = "filename", sort = FALSE)
  # Convert W to mW for legible ticks. The ordinate stays in absolute units.
  data$mw_m2_nm <- data$spectral_value * 1000
  panel <- function(group, letter, title, ymax) {
    d <- data[data$group == group, ]
    lux <- sort(unique(d$illuminance_lx))
    d$level <- factor(d$illuminance_lx, levels = lux,
                      labels = vapply(lux, format, character(1), trim = TRUE))
    shade <- c("#384651", "#746394", "#007669", "#AD661D", "#AD414E")
    if (length(lux) == 4L) shade <- shade[c(1, 2, 3, 4)]
    ggplot2::ggplot(d, ggplot2::aes(x = wavelength_nm, y = mw_m2_nm, group = filename, colour = level)) +
      ggplot2::geom_line(linewidth = .54, lineend = "round") +
      ggplot2::scale_colour_manual(values = shade, name = "Photopic illuminance (lx)") +
      ggplot2::scale_x_continuous(breaks = seq(400, 700, 100), limits = c(380, 780),
                                  expand = ggplot2::expansion(mult = 0)) +
      ggplot2::scale_y_continuous(limits = c(0, ymax), breaks = seq(0, ymax, length.out = 5),
        labels = if (ymax < 1) function(x) sprintf("%.2f", x) else function(x) sprintf("%.0f", x),
        expand = ggplot2::expansion(mult = c(0, .015))) +
      ggplot2::labs(title = src$panel_title(letter, title), x = "Wavelength (nm)",
        y = if (letter == "A") "Spectral irradiance (mW/m²/nm)" else NULL) +
      ggplot2::guides(colour = ggplot2::guide_legend(nrow = 2, byrow = TRUE, title.position = "top",
        override.aes = list(linewidth = .9))) +
      src$theme_solarized(9.8) +
      ggplot2::theme(text = ggplot2::element_text(family = "Arial"),
        panel.background = panel_area, axis.text = ggplot2::element_text(size = 9),
        legend.position = "bottom", legend.justification = "left",
        legend.box.just = "left", legend.byrow = TRUE,
        legend.title = ggplot2::element_text(face = "plain", size = 8.8),
        legend.text = ggplot2::element_text(size = 8.5),
        legend.key.width = grid::unit(13, "pt"), legend.key.height = grid::unit(10, "pt"),
        legend.spacing.x = grid::unit(2, "pt"), legend.margin = ggplot2::margin(0, 0, 0, 0),
        plot.margin = ggplot2::margin(5, 6, 2, 3))
  }
  plot <- patchwork::wrap_plots(panel("lower", "A", "Lower illuminance", .20),
                               panel("higher", "B", "Higher illuminance", 20), nrow = 1)
  figdir <- file.path(project_root, "outputs/figures/cell_reports_medicine")
  tabdir <- file.path(project_root, "outputs/tables")
  dir.create(figdir, recursive = TRUE, showWarnings = FALSE)
  dir.create(tabdir, recursive = TRUE, showWarnings = FALSE)
  utils::write.csv(inv, file.path(tabdir, "jeti_spectra_inventory.csv"), row.names = FALSE, na = "")
  out <- file.path(figdir, "supp_jeti_spectra")
  png_device <- function(filename, width, height, units = "in", res = 450, bg = "white", ...) {
    if (capabilities("aqua")) {
      grDevices::png(filename, width = width, height = height, units = units,
                     res = res, bg = bg, type = "quartz")
    } else {
      ragg::agg_png(filename, width = width, height = height, units = units, res = res, background = bg)
    }
  }
  ggplot2::ggsave(paste0(out, ".png"), plot, width = 6.7, height = 3.42,
    units = "in", dpi = 450, bg = "white", device = png_device)
  if (capabilities("aqua")) {
    grDevices::quartz(type = "pdf", file = paste0(out, ".pdf"), width = 6.7, height = 3.42,
                      family = "Arial", bg = "white")
  } else {
    grDevices::cairo_pdf(paste0(out, ".pdf"), width = 6.7, height = 3.42,
                         family = "Arial", bg = "white")
  }
  tryCatch(print(plot), finally = grDevices::dev.off())
  invisible(parsed)
}
