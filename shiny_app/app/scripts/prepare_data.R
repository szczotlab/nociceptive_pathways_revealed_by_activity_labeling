# Convert the SC_GeneBrowser Matlab variable (Zenodo record 25457836) into the
# compact format used by the Shiny app:
#   data/cells.rds  - per-cell metadata (UMAP, cluster, stimulus, CaMPARI, area)
#   data/genes.rds  - all gene names and their row in the HDF5 file (NA = no counts)
#   data/expr.h5    - "normed" (float) and "raw" (int) cells x genes matrices,
#                     chunked per gene so that one gene is read at a time
#
# Usage: Rscript scripts/prepare_data.R path/to/deFaria_Carballo_Capitan_data.mat [out_dir]

suppressMessages({
  library(R.matlab)
  library(hdf5r)
})

args <- commandArgs(trailingOnly = TRUE)
mat_file <- if (length(args) >= 1) args[1] else "deFaria_Carballo_Capitan_data.mat"
out_dir  <- if (length(args) >= 2) args[2] else "data"
dir.create(out_dir, showWarnings = FALSE, recursive = TRUE)

message("Reading ", mat_file)
d <- readMat(mat_file)

gene_names <- trimws(as.vector(d$gene.name))
raw    <- d$sparse.matrix   # cells x genes, UMI counts
normed <- d$normed.matrix   # cells x genes, log-normalized
stopifnot(ncol(raw) == length(gene_names), nrow(raw) == nrow(d$umap))

# Only genes detected in at least one cell are stored; others are all zero.
# NaN marks genes that were not measured in a sequencing batch; they are kept
# as NaN (normed) / NA (raw) so the app can treat those cells as "not measured".
detected <- which(colSums(raw, na.rm = TRUE) > 0)
message(length(detected), " of ", length(gene_names), " genes detected")

genes <- data.frame(gene = gene_names, h5_index = NA_integer_)
genes$h5_index[detected] <- seq_along(detected)
genes <- genes[!duplicated(genes$gene), ]
saveRDS(genes, file.path(out_dir, "genes.rds"))

cells <- data.frame(
  cell_id  = as.vector(d$cell.id),
  UMAP1    = d$umap[, 1],
  UMAP2    = d$umap[, 2],
  cluster  = as.integer(d$louvain[, 1]),
  stimulus = as.integer(as.vector(d$stimuli)),
  red      = as.vector(d$red.intesity),
  green    = as.vector(d$green.intensity),
  area     = as.vector(d$area)
)
saveRDS(cells, file.path(out_dir, "cells.rds"))

h5_file <- file.path(out_dir, "expr.h5")
if (file.exists(h5_file)) file.remove(h5_file)
h5 <- H5File$new(h5_file, mode = "w")
n_cells <- nrow(cells)
h5$create_dataset("normed", robj = normed[, detected], dtype = h5types$H5T_NATIVE_FLOAT,
                  chunk_dims = c(n_cells, 1), gzip_level = 6)
h5$create_dataset("raw", robj = round(raw[, detected]), dtype = h5types$H5T_NATIVE_INT,
                  chunk_dims = c(n_cells, 1), gzip_level = 6)
h5$close_all()

message("Wrote ", out_dir, " (expr.h5: ",
        round(file.size(h5_file) / 1e6), " MB)")
