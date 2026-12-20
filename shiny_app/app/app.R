# SC Gene Browser (web) - de-Faria, Carballo, Maidana Capitan et al.
# Shiny port of the Matlab SC_GeneBrowser for "Hierarchical organization of pelvic
# nociceptive pathways revealed by activity labeling". Helpers live in R/.

library(shiny)
library(ggplot2)

app_title <- "Pelvic nociceptive pathways: single-cell gene browser"

# --- UI -----------------------------------------------------------------------

tab_umap <- tabPanel(
  "UMAP explorer",
  h4("Cell information and gene expression on the UMAP"),
  p("Choose what you are exploring and view side-by-side.",
    "Select the gene and the subset of cells (control or a stimulus ensemble). Plots update automatically."),
  fluidRow(
    column(6, class = "panel-left", umapPanelUI("left", "Panel A", explore = "cluster")),
    column(6, umapPanelUI("right", "Panel B", explore = "normed"))
  )
)

tab_clusters <- tabPanel(
  "Expression per cluster",
  h4("Gene expression across Louvain clusters"),
  p("Dot, violin and box-and-whisker plots of normalized and raw expression of one gene",
    "for the cells in the selected subset, grouped by cluster."),
  fluidRow(
    column(3,
           selectizeInput("bx_gene", "Gene...", choices = "Nefh", selected = "Nefh",
                          options = list(placeholder = "Type a gene, e.g. Nefh", maxOptions = 100)),
           selectInput("bx_subset", "In...", subset_choices),
           textInput("bx_order", "Cluster order:", default_cluster_order),
           helpText("Cluster numbers separated by spaces. Clusters not listed are not shown",
                    "(17 = Unassigned is left out by default)."),
           checkboxGroupInput("bx_types", "Plots:", c("Box-and-whisker plot" = "box", "Dot plot" = "dot",
                                                     "Violin plot" = "violin"),
                              selected = c("box", "dot", "violin")),
           toggle_button("bx_tog", "Adjust graphics controls"),
           conditionalPanel("input.bx_tog % 2 == 1", class = "control-box",
             radioButtons("bx_xlab", "Cluster labels:", c("Name" = "name", "Number" = "number"),
                          inline = TRUE),
             sliderInput("bx_size", "Dot size:", min = 0.25, max = 4, value = 1.25, step = 0.25),
             radioButtons("bx_font", "Font size:", c("Small" = 11, "Medium" = 14, "Large" = 17),
                          selected = 14, inline = TRUE)),
           br(),
           h5(strong("Cluster legend")),
           uiOutput("bx_legend")),
    column(9,
           conditionalPanel("input.bx_types.indexOf('box') >= 0",
                            plotOutput("bx_box", height = "380px"), downloadsUI("bx_box_dl", 12, 5)),
           conditionalPanel("input.bx_types.indexOf('dot') >= 0",
                            plotOutput("bx_dot", height = "380px"), downloadsUI("bx_dot_dl", 12, 5)),
           conditionalPanel("input.bx_types.indexOf('violin') >= 0",
                            plotOutput("bx_violin", height = "380px"), downloadsUI("bx_violin_dl", 12, 5)),
           h4("Summary statistics"),
           DT::DTOutput("bx_table"),
           downloadButton("bx_table_csv", "Download table (CSV)", class = "btn-sm"))
  )
)

tab_about <- tabPanel(
  "About",
  fluidRow(column(8,
    h4("About this browser"),
    p("This browser accompanies the article:"),
    p(strong("Hierarchical organization of pelvic nociceptive pathways revealed by activity labeling."),
      br(),
      "de-Faria FM*, Carballo GB*, Maidana Capitan MB*, Szczot I, Brodzki M, Karlsson C,",
      "Nascimento LF, Olausson H, Larsson M, Szczot M. 2025. (*equal contribution)"),
    p("It lets you explore single-cell RNA sequencing data of", nrow(cells),
      "DRG neurons, including neurons activity-labelled with CaMPARI in response to",
      "pelvic and cutaneous stimuli and neurons traced from the colon and skin.",
      "It is a web version of the Matlab application SC_GeneBrowser."),
    h4("How to use"),
    tags$ul(
      tags$li(strong("UMAP explorer:"), " two side-by-side panels. In each, choose what you are",
              "exploring (normalized expression, raw counts, CaMPARI fluorescence, Louvain clusters,",
              "stimulus groups or cell area), a gene, and the subset of cells", HTML("(<em>In...</em>).")),
      tags$li(strong("Visualization scaling:"), " Autoscale X% shows cells in the lowest X% of the",
              "value range in grey and saturates the highest X%; Manual sets the bottom and top",
              "of the colour scale explicitly. Small X% values make rare high expressors more visible."),
      tags$li(strong("Appearance:"), " colour map (including a custom two-colour map), face or rim",
              "drawing of cells, showing non-selected cells in grey", HTML("(<em>Show negatives</em>)"),
              "and marker size."),
      tags$li(strong("Expression per cluster:"), " dot, violin and box plots of one gene across",
              "clusters with summary statistics, for the selected subset of cells."),
      tags$li("Gene names use mouse nomenclature (first letter upper case), e.g. Avil, Piezo2, Calca.")),
    h4("Data and code"),
    tags$ul(
      tags$li("Data shown here: ", a("Zenodo 10.5281/zenodo.25457836",
                                     href = "https://doi.org/10.5281/zenodo.25457836", target = "_blank")),
      tags$li("Raw data and analysis notebooks: ",
              a("Zenodo 10.5281/zenodo.17369243", href = "https://doi.org/10.5281/zenodo.17369243",
                target = "_blank")),
      tags$li("Source code (analysis, Matlab application and this browser): ",
              a("GitHub", href = "https://github.com/szczotlab/nociceptive_pathways_revealed_by_activity_labeling",
                target = "_blank"))),
    p("Normalized expression is log-transformed, cell-wise normalized expression; raw counts are UMI",
      "counts from the gene-by-cell matrix. CaMPARI fluorescence is background-corrected (AU)."),
    p(a("Laboratory of Sensory Perception", href = "https://liu.se/en/employee/marsz29", target = "_blank"),
      ", Linköping University.")),
    column(4,
      h4("Louvain clusters"),
      uiOutput("about_legend"),
      h4("Stimulus groups"),
      tableOutput("about_stimuli")))
)

ui <- fluidPage(
  tags$head(tags$link(rel = "stylesheet", href = "style.css"),
            tags$title(app_title)),
  div(class = "app-header",
      h2(app_title),
      a(href = "https://liu.se/en/employee/marsz29", target = "_blank",
        img(src = "lab_logo.png", alt = "Laboratory of Sensory Perception, Linköping University",
            class = "lab-logo"))),
  navbarPage(NULL, id = "tabs", collapsible = TRUE,
             tab_umap, tab_clusters, tab_about),
  div(class = "app-footer",
      "de-Faria, Carballo, Maidana Capitan et al. | ",
      a("Data (Zenodo)", href = "https://doi.org/10.5281/zenodo.25457836", target = "_blank"), " | ",
      a("Source code (GitHub)",
        href = "https://github.com/szczotlab/nociceptive_pathways_revealed_by_activity_labeling",
        target = "_blank"))
)

# --- Server -------------------------------------------------------------------

cluster_legend <- function(ids = cluster_info$id) {
  info <- cluster_info[match(ids, cluster_info$id), ]
  tags$table(class = "cluster-legend", lapply(seq_len(nrow(info)), function(i) {
    tags$tr(tags$td(span(class = "swatch", style = paste0("background:", info$colour[i]))),
            tags$td(info$id[i]), tags$td(info$name[i]))
  }))
}

server <- function(input, output, session) {
  umapPanelServer("left", gene = "Avil")
  umapPanelServer("right", gene = "Avil")

  # Expression per cluster
  updateSelectizeInput(session, "bx_gene", choices = genes$gene, selected = "Nefh", server = TRUE)
  bx_order <- reactive(parse_cluster_order(input$bx_order))
  bx_data <- reactive({
    req(input$bx_gene)
    cluster_plot_data(input$bx_gene, subset_mask(input$bx_subset), bx_order())
  })
  bx_plot <- function(type, name) {
    reactive({
      df <- bx_data()
      validate(need(nrow(df) > 0, paste("No cells of the selected clusters in this subset,",
                                        "or the gene was not measured in these cells.")))
      set.seed(1)
      plot_clusters(df, type, bx_order(), x_labels = input$bx_xlab, point_size = input$bx_size,
                    title = paste0(name, ": ", input$bx_gene, " expression per cluster in ",
                                   subset_label(input$bx_subset)),
                    font_size = as.numeric(input$bx_font))
    })
  }
  bx_plots <- list(dot = bx_plot("dot", "Dot plot"), violin = bx_plot("violin", "Violin plot"),
                   box = bx_plot("box", "Box-and-whisker plot"))
  for (type in names(bx_plots)) local({
    type <- type
    output[[paste0("bx_", type)]] <- renderPlot(bx_plots[[type]](), res = 96)
    downloadsServer(paste0("bx_", type, "_dl"), input, output, bx_plots[[type]],
                    function() paste0(type, "_", input$bx_gene, "_", subset_label(input$bx_subset)))
  })
  bx_stats <- reactive(cluster_stats(bx_data(), bx_order()))
  output$bx_table <- DT::renderDT({
    DT::formatRound(DT::datatable(bx_stats(), rownames = FALSE,
                                  options = list(dom = "t", pageLength = 50)),
                    c("Normalized Q1", "Normalized median", "Normalized Q3"), digits = 3)
  })
  output$bx_table_csv <- downloadHandler(
    filename = function() paste0("cluster_stats_", input$bx_gene, "_",
                                 gsub("[^A-Za-z0-9]+", "_", subset_label(input$bx_subset)), ".csv"),
    content = function(file) utils::write.csv(cbind(Gene = input$bx_gene, Subset = subset_label(input$bx_subset),
                                                    bx_stats()), file, row.names = FALSE))
  output$bx_legend <- renderUI(cluster_legend(bx_order()))

  # About
  output$about_legend <- renderUI(cluster_legend())
  output$about_stimuli <- renderTable(data.frame(
    Group = stimulus_info$label,
    Cells = as.vector(table(factor(cells$stimulus, levels = stimulus_info$id)))))
}

shinyApp(ui, server)
