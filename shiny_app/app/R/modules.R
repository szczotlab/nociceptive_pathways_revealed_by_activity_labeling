# UI building blocks: plot download controls and the UMAP explorer panel
# (one panel = one "figure" of the Matlab SC_GeneBrowser).

explore_choices <- c("Normalized expression" = "normed",
                     "Raw gene counts" = "raw",
                     "CaMPARI fluorescence levels" = "campari",
                     "Louvain clusters" = "cluster",
                     "Stimulus groups" = "stimulus",
                     "Cell area" = "area")

toggle_button <- function(id, label) {
  actionButton(id, label, class = "btn-default btn-sm toggle-btn")
}

downloadsUI <- function(id, width = 8, height = 8) {
  div(class = "download-row",
      numericInput(paste0(id, "_h"), "Height (in):", height, min = 2, max = 30, width = "110px"),
      numericInput(paste0(id, "_w"), "Width (in):", width, min = 2, max = 30, width = "110px"),
      downloadButton(paste0(id, "_pdf"), "Download PDF", class = "btn-sm"),
      downloadButton(paste0(id, "_png"), "Download PNG", class = "btn-sm"))
}

downloadsServer <- function(id, input, output, plot, filename) {
  save_plot <- function(ext) {
    downloadHandler(
      filename = function() paste0(gsub("[^A-Za-z0-9_.-]+", "_", filename()), ".", ext),
      content = function(file) {
        device <- if (ext == "pdf") grDevices::cairo_pdf else "png"
        ggsave(file, plot(), device = device, bg = "white", dpi = 300,
               height = input[[paste0(id, "_h")]] %||% 8, width = input[[paste0(id, "_w")]] %||% 8,
               units = "in")
      })
  }
  output[[paste0(id, "_pdf")]] <- save_plot("pdf")
  output[[paste0(id, "_png")]] <- save_plot("png")
}

umapPanelUI <- function(id, heading, explore = "cluster", gene = "Avil") {
  ns <- NS(id)
  continuous <- "['normed', 'raw', 'campari', 'area'].indexOf(input.explore) >= 0"
  tagList(
    h4(heading),
    fluidRow(
      column(6,
             radioButtons(ns("explore"), "You are exploring...", explore_choices, selected = explore),
             conditionalPanel("input.explore == 'campari'", ns = ns,
                              radioButtons(ns("channel"), "CaMPARI channel:",
                                           c("Red" = "red", "Green" = "green", "Ratio red/green" = "ratio"),
                                           inline = TRUE))),
      column(6,
             conditionalPanel("input.explore == 'normed' || input.explore == 'raw'", ns = ns,
                              selectizeInput(ns("gene"), "Gene...", choices = gene, selected = gene,
                                             options = list(placeholder = "Type a gene, e.g. Avil",
                                                            maxOptions = 100))),
             selectInput(ns("subset"), "In...", subset_choices),
             helpText("All plots respect the selected subset of cells."))
    ),
    conditionalPanel(continuous, ns = ns,
      toggle_button(ns("tog_scale"), "Adjust visualization scaling"),
      conditionalPanel("input.tog_scale % 2 == 1", ns = ns, class = "control-box",
        radioButtons(ns("scale_mode"), NULL,
                     c("Autoscale" = "auto", "Manual" = "manual"), inline = TRUE),
        conditionalPanel("input.scale_mode == 'auto'", ns = ns,
          numericInput(ns("auto_pct"), "Auto %:", 5, min = 0, max = 49, step = 0.5, width = "120px"),
          helpText("Cells in the lowest X% of the value range are shown in grey and",
                   "cells in the highest X% saturate the colour map.")),
        conditionalPanel("input.scale_mode == 'manual'", ns = ns,
                         uiOutput(ns("manual_ui"))))
    ),
    toggle_button(ns("tog_look"), "Adjust appearance"),
    conditionalPanel("input.tog_look % 2 == 1", ns = ns, class = "control-box",
      fluidRow(
        column(6,
               conditionalPanel(continuous, ns = ns,
                 selectInput(ns("cmap"), "Heatmap type:", c(names(colormaps), "Custom")),
                 conditionalPanel("input.cmap == 'Custom'", ns = ns,
                   textInput(ns("cmap_bottom"), "Bottom colour (name or #hex):", "#000000"),
                   textInput(ns("cmap_top"), "Top colour (name or #hex):", "#E5E5E5"))),
               radioButtons(ns("marker"), "Draw cells with:", c("Face" = "face", "Rim" = "rim"),
                            inline = TRUE),
               checkboxInput(ns("show_grey"), "Show negatives (other cells in grey)", TRUE)),
        column(6,
               sliderInput(ns("size"), "Marker size:", min = 0.25, max = 5, value = 1.5, step = 0.25),
               radioButtons(ns("order"), "Overlapping cells, drawn on top:",
                            c("Highest values" = "max", "Dataset order" = "original", "Random" = "random"),
                            inline = TRUE),
               helpText("Only matters where cells overlap (most visible with large markers).",
                        "Dataset order: as listed in the published data, control cells first,",
                        "so stimulated cells cover control cells."),
               conditionalPanel("input.explore == 'cluster'", ns = ns,
                                checkboxInput(ns("labels"), "Show cluster numbers", FALSE)),
               radioButtons(ns("font"), "Font size:", c("Small" = 11, "Medium" = 14, "Large" = 17),
                            selected = 14, inline = TRUE)))
    ),
    shinycssloaders::withSpinner(
      plotOutput(ns("plot"), height = "620px",
                 hover = hoverOpts(ns("hover"), delay = 100, delayType = "throttle")),
      type = 6, color = "#3c8dbc"),
    div(class = "hover-info", uiOutput(ns("hover_info"))),
    downloadsUI(ns("dl"))
  )
}

umapPanelServer <- function(id, gene = "Avil") {
  moduleServer(id, function(input, output, session) {
    updateSelectizeInput(session, "gene", choices = genes$gene, selected = gene, server = TRUE)

    discrete <- reactive(input$explore %in% c("cluster", "stimulus"))
    selected <- reactive(subset_mask(input$subset))

    values <- reactive({
      switch(input$explore,
             normed = , raw = { req(input$gene); get_gene(input$gene, input$explore) },
             campari = switch(input$channel,
                              red = cells$red, green = cells$green,
                              ratio = ifelse(cells$green > 0, cells$red / cells$green, NA)),
             area = cells$area,
             cluster = cluster_factor,
             stimulus = stimulus_factor)
    })

    value_name <- reactive({
      switch(input$explore,
             normed = paste(input$gene, "normalized expression"),
             raw = paste(input$gene, "raw UMI counts"),
             campari = paste("CaMPARI", c(red = "red", green = "green", ratio = "red/green ratio")[[input$channel]]),
             area = "Cell area (pixels)",
             cluster = "Louvain clusters",
             stimulus = "Stimulus groups")
    })

    data_range <- reactive({
      req(!discrete())
      v <- values()[selected()]
      v <- v[is.finite(v)]
      if (length(v) == 0) c(0, 1) else range(v)
    })

    output$manual_ui <- renderUI({
      r <- data_range()
      lo <- min(0, r[1])
      hi <- if (r[2] > lo) r[2] else lo + 1
      tagList(
        sliderInput(session$ns("manual"), "Bottom / Top:", min = signif(lo, 3), max = signif(hi, 3),
                    value = c(signif(lo, 3), signif(hi, 3)), step = signif((hi - lo) / 200, 2)),
        helpText("Cells below Bottom are shown in grey; cells above Top saturate the colour map."))
    })

    limits <- reactive({
      r <- data_range()
      if (identical(input$scale_mode, "manual") && !is.null(input$manual)) {
        l <- input$manual
      } else {
        p <- (if (is.numeric(input$auto_pct) && !is.na(input$auto_pct)) input$auto_pct else 5) / 100
        l <- c(r[1] + p * diff(r), r[2] - p * diff(r))
      }
      if (l[2] <= l[1]) l[2] <- l[1] + max(abs(l[1]) * 0.01, 1e-6)
      l
    })

    plot_obj <- reactive({
      v <- values()
      sel <- selected()
      subtitle <- paste0("In ", subset_label(input$subset), " (", sum(sel), " cells)")
      if (discrete()) {
        info <- if (input$explore == "cluster") cluster_info else stimulus_info
        colours <- setNames(info$colour, info$label)
        lims <- NULL
      } else {
        lims <- limits()
        r <- data_range()
        colours <- get_colormap(input$cmap, input$cmap_bottom, input$cmap_top)
        subtitle <- paste0(subtitle, "\nmax ", signif(r[2], 4), ", min ", signif(r[1], 4),
                           "; colour scale ", signif(lims[1], 3), " – ", signif(lims[2], 3))
        if (input$explore %in% c("normed", "raw") &&
            is.na(genes$h5_index[match(input$gene, genes$gene)])) {
          subtitle <- paste0(subtitle, "\n(gene not detected in any cell)")
        }
        n_missing <- sum(sel & is.na(v))
        if (n_missing > 0) {
          subtitle <- paste0(subtitle, "\n(", n_missing, " cells not measured, shown in grey)")
        }
      }
      if (input$order == "random") set.seed(1)
      plot_umap(v, sel, discrete(), lims, colours,
                point_size = input$size, rim = input$marker == "rim",
                show_grey = input$show_grey, order = input$order,
                show_labels = input$explore == "cluster" && isTRUE(input$labels), title = value_name(), subtitle = subtitle,
                legend_title = if (discrete()) NULL else "",
                font_size = as.numeric(input$font))
    })

    output$plot <- renderPlot(plot_obj(), res = 96)

    output$hover_info <- renderUI({
      h <- input$hover
      if (is.null(h)) return(helpText("Hover over a cell to see its details."))
      df <- cells
      df$value <- values()
      df$cluster_label <- cluster_factor
      df$stimulus_label <- stimulus_factor
      pt <- nearPoints(df, h, xvar = "UMAP1", yvar = "UMAP2", threshold = 6, maxpoints = 1)
      if (nrow(pt) == 0) return(helpText("Hover over a cell to see its details."))
      val <- if (discrete()) "" else paste0(" | <b>", value_name(), ":</b> ",
                                            if (is.na(pt$value)) "not measured" else signif(pt$value, 4))
      HTML(paste0("<b>Cell id:</b> ", pt$cell_id,
                  " | <b>Cluster:</b> ", pt$cluster_label,
                  " | <b>Stimulus:</b> ", pt$stimulus_label, val))
    })

    downloadsServer("dl", input, output, plot_obj,
                    function() paste0("UMAP_", value_name(), "_", subset_label(input$subset)))
  })
}
