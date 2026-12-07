# Public subset of the study's plotting theme, limited to Figure S21.
solarized <- c(
  base03 = "#002b36", base02 = "#073642", base01 = "#586e75",
  base00 = "#657b83", base0 = "#839496", base1 = "#93a1a1",
  base2 = "#eee8d5", base3 = "#fdf6e3", yellow = "#b58900",
  orange = "#cb4b16", red = "#dc322f", magenta = "#d33682",
  violet = "#6c71c4", blue = "#268bd2", cyan = "#2aa198", green = "#859900"
)
panel_title <- function(letter, title) {
  bquote(bold(.(letter)) ~ .(title))
}

theme_solarized <- function(base_size = 10.5, markdown_strips = FALSE) {
  strip_element <- if (markdown_strips) {
    ggtext::element_markdown(face = "plain", color = solarized[["base01"]])
  } else {
    ggplot2::element_text(face = "plain", color = solarized[["base01"]])
  }
  ggplot2::theme_minimal(base_size = base_size, base_family = "sans") +
    ggplot2::theme(
      plot.background = ggplot2::element_rect(fill = "white", color = NA),
      panel.background = ggplot2::element_rect(fill = solarized[["base3"]], color = NA),
      legend.background = ggplot2::element_rect(fill = "white", color = NA),
      legend.box.background = ggplot2::element_rect(fill = "white", color = NA),
      legend.key = ggplot2::element_rect(fill = "white", color = NA),
      text = ggplot2::element_text(color = solarized[["base01"]]),
      plot.title = ggplot2::element_text(
        size = ggplot2::rel(1.05), face = "plain", color = solarized[["base01"]],
        margin = ggplot2::margin(0, 0, 8, 0)
      ),
      plot.subtitle = ggplot2::element_text(
        size = ggplot2::rel(0.88), color = solarized[["base00"]],
        margin = ggplot2::margin(0, 0, 8, 0)
      ),
      plot.caption = ggplot2::element_text(
        size = ggplot2::rel(0.76), color = solarized[["base00"]], hjust = 0,
        margin = ggplot2::margin(8, 0, 0, 0)
      ),
      axis.title = ggplot2::element_text(face = "plain", color = solarized[["base01"]]),
      axis.text = ggplot2::element_text(color = solarized[["base01"]]),
      panel.grid.minor = ggplot2::element_blank(),
      panel.grid.major = ggplot2::element_line(
        linewidth = 0.3, color = solarized[["base2"]], linetype = "dashed"
      ),
      strip.text = strip_element,
      strip.background = ggplot2::element_rect(fill = solarized[["base2"]], color = NA),
      legend.title = ggplot2::element_text(face = "bold"),
      legend.key.height = grid::unit(0.45, "cm"),
      plot.margin = ggplot2::margin(8, 10, 8, 8)
    )
}
# Labels and ungrouped interval geometry follow the same muted text/ink tone.
for (geometry in c("text", "label", "point", "line", "path", "segment", "errorbar")) {
  ggplot2::update_geom_defaults(geometry, list(colour = solarized[["base01"]]))
}
