# Plotting helpers: colour maps, UMAP scatter, per-cluster plots.

colormaps <- list(
  "Jet"             = c("#00007F", "#0000FF", "#007FFF", "#00FFFF", "#7FFF7F",
                        "#FFFF00", "#FF7F00", "#FF0000", "#7F0000"),
  "Parula"          = c("#352A87", "#0F5CDD", "#1481D6", "#06A4CA", "#2EB7A4",
                        "#87BF77", "#D1BB59", "#FEC832", "#F9FB0E"),
  "Hot"             = c("#000000", "#FF0000", "#FFFF00", "#FFFFFF"),
  "Hsv"             = grDevices::hsv(seq(0, 1, length.out = 7)),
  "Viridis"         = grDevices::hcl.colors(9, "Viridis"),
  "Inferno"         = grDevices::hcl.colors(9, "Inferno"),
  "Blue-Yellow-Red" = c("#313695", "#4575B4", "#74ADD1", "#ABD9E9", "#E0F3F8",
                        "#FFFFBF", "#FEE090", "#FDAE61", "#F46D43", "#D73027", "#A50026"),
  "White-Red"       = c("#FFF7EC", "#FEE8C8", "#FDD49E", "#FDBB84", "#FC8D59",
                        "#EF6548", "#D7301F", "#B30000", "#7F0000")
)

is_colour <- function(x) !inherits(try(grDevices::col2rgb(x), silent = TRUE), "try-error")

get_colormap <- function(name, bottom = NULL, top = NULL) {
  if (identical(name, "Custom")) {
    bottom <- if (is_colour(bottom)) bottom else "#000000"
    top <- if (is_colour(top)) top else "#E5E5E5"
    return(c(bottom, top))
  }
  colormaps[[name]] %||% colormaps[["Jet"]]
}

grey_cells <- "#E5E5E5"

# UMAP scatter coloured by `value`. Cells outside `selected` (and, for continuous
# values, cells below limits[1]) are drawn in grey underneath when show_grey = TRUE.
plot_umap <- function(value, selected, discrete, limits = NULL, colours,
                      point_size = 1.5, rim = FALSE, show_grey = TRUE,
                      order = "max", show_labels = FALSE, title = NULL,
                      subtitle = NULL, legend_title = NULL, font_size = 14) {
  df <- data.frame(UMAP1 = cells$UMAP1, UMAP2 = cells$UMAP2, value = value)
  fg <- selected & !is.na(value)
  if (!discrete) fg <- fg & is.finite(value) & value >= limits[1]
  fg_df <- df[fg, ]
  if (!discrete && order == "max") fg_df <- fg_df[order(fg_df$value), ]
  if (order == "random") fg_df <- fg_df[sample(nrow(fg_df)), ]

  p <- ggplot(mapping = aes(UMAP1, UMAP2)) +
    coord_equal(xlim = range(cells$UMAP1), ylim = range(cells$UMAP2)) +
    theme_void(base_size = font_size) +
    theme(legend.position = if (discrete) "right" else "bottom",
          plot.title = element_text(face = "bold"),
          plot.margin = margin(5, 5, 5, 5)) +
    labs(title = title, subtitle = subtitle, colour = legend_title)
  if (show_grey) {
    p <- p + geom_point(data = df[!fg, ], colour = grey_cells, size = point_size, shape = 16)
  }
  p <- p + geom_point(data = fg_df, aes(colour = value), size = point_size,
                      shape = if (rim) 1 else 16, stroke = if (rim) 0.7 else 0.5)
  if (discrete) {
    p <- p + scale_colour_manual(values = colours, drop = TRUE) +
      guides(colour = guide_legend(override.aes = list(size = 4, shape = 16)))
    if (show_labels && nrow(fg_df) > 0) {
      centres <- aggregate(cbind(UMAP1, UMAP2) ~ value, data = fg_df, FUN = median)
      p <- p + geom_label(data = centres, aes(label = sub(" .*", "", value)),
                          size = font_size / 4, fill = "white", colour = "black", alpha = 0.8)
    }
  } else {
    p <- p + scale_colour_gradientn(colours = colours, limits = limits,
                                    oob = scales::squish) +
      guides(colour = guide_colourbar(barwidth = grid::unit(0.45, "npc"),
                                      barheight = grid::unit(0.8, "lines"),
                                      title.vjust = 0.9))
  }
  p
}

# Horizontal offsets that spread points proportionally to their density, as in
# SC_GeneBrowser's calculateJitter (one_sided = points only right of centre).
density_jitter <- function(y, one_sided = FALSE, width = 0.4) {
  n <- length(y)
  if (n < 2 || diff(range(y)) == 0) {
    w <- rep(width, n)
  } else {
    d <- stats::density(y)
    w <- stats::approx(d$x, d$y / max(d$y) * width, xout = y, rule = 2)$y
  }
  if (one_sided) stats::runif(n) * w else (stats::runif(n) - 0.5) * 2 * w
}

# Long data frame of normalized and raw expression of one gene in the selected
# cells, restricted to the clusters in `order` (x positions follow `order`).
cluster_plot_data <- function(gene, selected, order) {
  normed <- get_gene(gene, "normed")
  raw <- get_gene(gene, "raw")
  # cells where the gene was not measured (NaN, other sequencing batch) are left out
  keep <- selected & cells$cluster %in% order & !is.na(normed) & !is.na(raw)
  normed <- normed[keep]
  raw <- raw[keep]
  cl <- cells$cluster[keep]
  data.frame(
    cluster = rep(cl, 2),
    pos = rep(match(cl, order), 2),
    measure = factor(rep(c("Normalized expression", "Raw UMI counts"), each = length(cl)),
                     levels = c("Normalized expression", "Raw UMI counts")),
    value = c(normed, raw)
  )
}

# type: "dot", "violin" or "box"
plot_clusters <- function(df, type, order, x_labels = "number", point_size = 1.5,
                          title = NULL, font_size = 14) {
  info <- cluster_info[match(order, cluster_info$id), ]
  colours <- setNames(info$colour, info$id)
  df$cluster <- factor(df$cluster, levels = order)
  groups <- split(df, list(df$pos, df$measure), drop = TRUE)
  df <- do.call(rbind, lapply(groups, function(g) {
    g$x <- g$pos + density_jitter(g$value, one_sided = type == "violin")
    g
  }))

  p <- ggplot(df) +
    facet_wrap(~measure, scales = "free_y", ncol = 2) +
    scale_colour_manual(values = colours, guide = "none") +
    scale_fill_manual(values = colours, guide = "none") +
    scale_x_continuous(breaks = seq_along(order), limits = c(0.4, length(order) + 0.6),
                       labels = if (x_labels == "name") info$label else info$id) +
    labs(title = title, x = "Cluster", y = NULL) +
    theme_bw(base_size = font_size) +
    theme(strip.text = element_text(face = "bold"),
          plot.title = element_text(face = "bold"),
          panel.grid.minor = element_blank(),
          axis.text.x = if (x_labels == "name") element_text(angle = 45, hjust = 1) else element_text())

  if (type == "violin") {
    dens <- do.call(rbind, lapply(groups, function(g) {
      if (nrow(g) < 2 || diff(range(g$value)) == 0) return(NULL)
      d <- stats::density(g$value)
      f <- d$y / max(d$y) * 0.4
      data.frame(x = c(g$pos[1] - f, rep(g$pos[1], length(f))),
                 y = c(d$x, rev(d$x)), cluster = g$cluster[1], measure = g$measure[1],
                 id = paste(g$pos[1], g$measure[1]))
    }))
    if (!is.null(dens)) {
      dens$cluster <- factor(dens$cluster, levels = order)
      p <- p + geom_polygon(data = dens, aes(x, y, fill = cluster, group = id), alpha = 0.3)
    }
  }
  if (type == "box") {
    stats <- do.call(rbind, lapply(groups, function(g) {
      q <- stats::quantile(g$value, c(0.25, 0.5, 0.75), type = 5, names = FALSE)
      iqr <- q[3] - q[1]
      data.frame(pos = g$pos[1], cluster = g$cluster[1], measure = g$measure[1],
                 q1 = q[1], med = q[2], q3 = q[3],
                 lo = max(min(g$value), q[1] - 1.5 * iqr),
                 hi = min(max(g$value), q[3] + 1.5 * iqr))
    }))
    stats$cluster <- factor(stats$cluster, levels = order)
    p <- p +
      geom_point(aes(x, value, colour = cluster), size = point_size, alpha = 0.5, shape = 16) +
      geom_rect(data = stats, aes(xmin = pos - 0.2, xmax = pos + 0.2, ymin = q1, ymax = q3,
                                  colour = cluster), fill = NA, linewidth = 1.1) +
      geom_segment(data = stats, aes(x = pos - 0.2, xend = pos + 0.2, y = med, yend = med,
                                     colour = cluster), linewidth = 1.1) +
      geom_segment(data = stats, aes(x = pos, xend = pos, y = lo, yend = q1, colour = cluster),
                   linewidth = 1.1) +
      geom_segment(data = stats, aes(x = pos, xend = pos, y = q3, yend = hi, colour = cluster),
                   linewidth = 1.1)
  } else {
    p <- p + geom_point(aes(x, value, colour = cluster), size = point_size, shape = 16)
  }
  p
}

# Per-cluster summary statistics (quartiles as in Matlab's prctile).
cluster_stats <- function(df, order) {
  q <- function(x, p) if (length(x)) stats::quantile(x, p, type = 5, names = FALSE) else NA
  rows <- lapply(order, function(id) {
    n <- df$value[df$cluster == id & df$measure == "Normalized expression"]
    r <- df$value[df$cluster == id & df$measure == "Raw UMI counts"]
    data.frame(Cluster = id, Name = cluster_info$name[cluster_info$id == id],
               Cells = length(n), `% expressing` = if (length(r)) round(100 * mean(r > 0), 1) else NA,
               `Normalized Q1` = q(n, 0.25), `Normalized median` = q(n, 0.5),
               `Normalized Q3` = q(n, 0.75), `Raw Q1` = q(r, 0.25),
               `Raw median` = q(r, 0.5), `Raw Q3` = q(r, 0.75), check.names = FALSE)
  })
  do.call(rbind, rows)
}
