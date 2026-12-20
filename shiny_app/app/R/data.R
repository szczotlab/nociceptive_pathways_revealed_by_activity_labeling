# Data access and dataset annotations. Files are produced by scripts/prepare_data.R.

data_dir <- Sys.getenv("SCGB_DATA_DIR", "data")

cells <- readRDS(file.path(data_dir, "cells.rds"))
genes <- readRDS(file.path(data_dir, "genes.rds"))
expr_h5 <- hdf5r::H5File$new(file.path(data_dir, "expr.h5"), mode = "r")

# Louvain clusters: names and colours as in the manuscript / SC_GeneBrowser
# (colours from colormap_chosen.mat, row = cluster number + 1).
cluster_info <- data.frame(
  id = c(0, 1, 2, 4, 5, 7, 8, 9, 10, 11, 13, 16, 17, 18),
  name = c("PEP3 (Adm)", "NP1 (Mrgprd)", "Aβ-LTMR (Calb1)", "C-LTMR (Th)",
           "NP2 (Mrgpra3/b4)", "PEP1 (Oprk1)", "PEP3 (S100a16)", "PEP1 (Adra2a)",
           "PEP2 (Smr2)", "NP3 (Sst)", "Aδ-LTMR (Ntrk2 high)", "PEP1 (Sstr2)",
           "Unassigned", "Prop. (Pvalb)"),
  colour = c("#565600", "#56FC00", "#009C7F", "#A9A300", "#47337F", "#00DBFF",
             "#F16527", "#A9917F", "#94427F", "#6094CE", "#5633FF", "#E3517F",
             "#CFD1D2", "#A92FFF")
)
cluster_info$label <- paste(cluster_info$id, cluster_info$name)

# Default cluster order used for the per-cluster plots in SC_GeneBrowser.
default_cluster_order <- "18 2 13 10 8 0 1 5 11 16 9 7 4"

stimulus_info <- data.frame(
  id = 0:12,
  # names as in stimuli_names of Main_Sequencing_2102cells_ConsecutiveStimuli_20261208.mat
  name = c("Control atlas", "Perianal brush", "Tail brush", "Tail pinch",
           "Colorectal stroke", "Hair pull", "Anorectal distension",
           "Colorectal distension", "Bladder stretch", "Hairy-skin brush",
           "Hairy-skin pinch", "Unbiased CTB anorectum tracing",
           "Unbiased CTB bladder tracing"),
  colour = c("#BBBBBB", "#E69F00", "#56B4E9", "#D55E00", "#009E73", "#CC79A7",
             "#0072B2", "#F0E442", "#882255", "#44AA99", "#332288", "#AA4499",
             "#117733")
)
stimulus_info$label <- paste0(stimulus_info$id, ": ", stimulus_info$name)

subset_choices <- c("X: All cells" = "all",
                    setNames(as.character(stimulus_info$id), stimulus_info$label))

subset_label <- function(subset) names(subset_choices)[subset_choices == subset]

subset_mask <- function(subset) {
  if (identical(subset, "all")) rep(TRUE, nrow(cells)) else cells$stimulus == as.integer(subset)
}

cluster_factor  <- factor(cells$cluster, levels = cluster_info$id, labels = cluster_info$label)
stimulus_factor <- factor(cells$stimulus, levels = stimulus_info$id, labels = stimulus_info$label)

# Expression of one gene in all cells; type is "normed" or "raw".
get_gene <- function(gene, type = c("normed", "raw")) {
  type <- match.arg(type)
  idx <- genes$h5_index[match(gene, genes$gene)]
  if (length(idx) == 0 || is.na(idx)) return(numeric(nrow(cells)))
  as.numeric(expr_h5[[type]][, idx])
}

# Parse "18 2 13, 10" into cluster numbers, keeping only existing clusters.
parse_cluster_order <- function(text) {
  ids <- suppressWarnings(as.integer(unlist(strsplit(text %||% "", "[^0-9]+"))))
  ids <- unique(ids[!is.na(ids) & ids %in% cluster_info$id])
  if (length(ids) == 0) parse_cluster_order(default_cluster_order) else ids
}
