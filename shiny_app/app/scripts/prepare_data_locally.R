# Download the published data from Zenodo and build the app's data files, for
# running the app from source (the Docker build does the same steps itself):
#   1. download deFaria_Carballo_Capitan_data.zip from Zenodo record 25457836
#      (doi:10.5281/zenodo.25457836) and check its MD5 checksum
#   2. extract the Matlab file
#   3. convert it with prepare_data.R into cells.rds, genes.rds and expr.h5
#   4. delete the downloaded zip and the extracted .mat file
#
# Needs the R packages R.matlab and hdf5r (see renv.lock). The download is about
# 190 MB and the extracted .mat file about 190 MB more; both are removed at the end.
#
# Run it from any folder, with
#   Rscript path/to/scripts/prepare_data_locally.R
# or in R / RStudio with source("path/to/scripts/prepare_data_locally.R")
# (the "Source" button in RStudio does the same). In RStudio the lines can also
# be run with "Run", as long as this script is the active editor tab.

# --- Settings -----------------------------------------------------------------

# Output folder for cells.rds, genes.rds and expr.h5, relative to the folder of
# this script (scripts/). It is created if it does not exist.
#   "data"    -> scripts/data
#   "out"     -> scripts/out
#   "../data" -> app/data, the folder the app reads its data from
out_dir <- "data"

# ------------------------------------------------------------------------------

zenodo_url <- "https://zenodo.org/records/25457836/files/deFaria_Carballo_Capitan_data.zip?download=1"
zip_md5    <- "84ab0fd6f9cf8b9bb2041b0c15efde23"
mat_name   <- "deFaria_Carballo_Capitan_data.mat"
out_files  <- c("cells.rds", "genes.rds", "expr.h5")

# Folder of this script: from source() (sys.frame(1)$ofile), from Rscript
# (the --file= entry R adds to its own command line) or, for code run line by
# line in RStudio, from the file open in the editor.
script_dir <- local({
  ofile <- tryCatch(sys.frame(1)$ofile, error = function(e) NULL)
  file_arg <- grep("^--file=", commandArgs(trailingOnly = FALSE), value = TRUE)
  path <- if (!is.null(ofile)) ofile else if (length(file_arg)) sub("^--file=", "", file_arg[1])
  # Code run line by line in RStudio: use the file open in the editor.
  if (is.null(path) && requireNamespace("rstudioapi", quietly = TRUE) &&
      rstudioapi::isAvailable()) {
    path <- rstudioapi::getSourceEditorContext()$path
    if (!nzchar(path)) path <- NULL   # an unsaved editor tab has no path
  }
  if (is.null(path)) {
    stop("Cannot tell where this script is. Run it with Rscript or source(), ",
         "or from RStudio with the script open in the editor.", call. = FALSE)
  }
  dirname(normalizePath(path))
})
convert_script <- file.path(script_dir, "prepare_data.R")
out_dir <- file.path(script_dir, out_dir)

# Never overwrite existing data files.
existing <- out_files[file.exists(file.path(out_dir, out_files))]
if (length(existing)) {
  stop("These files already exist in ", normalizePath(out_dir), ": ",
       paste(existing, collapse = ", "), ". Remove them first if you want to create new ",
       "files in this folder, or change out_dir at the top of this script.", call. = FALSE)
}
missing_pkgs <- c("R.matlab", "hdf5r")[!sapply(c("R.matlab", "hdf5r"), requireNamespace, quietly = TRUE)]
if (length(missing_pkgs)) {
  stop("Missing R packages: ", paste(missing_pkgs, collapse = ", "),
       '. Install them with renv::restore(lockfile = "renv.lock") from shiny_app/, ',
       "or install.packages().", call. = FALSE)
}

# Temporary folder for the zip and .mat file; the "finally" block deletes it at
# the end, also if a step fails.
tmp <- tempfile("scgb_data_")
dir.create(tmp)
tryCatch({
  message("Downloading ", zenodo_url)
  old_timeout <- options(timeout = max(3600, getOption("timeout")))
  zip_file <- file.path(tmp, "data.zip")
  download.file(zenodo_url, zip_file, mode = "wb", quiet = FALSE)
  options(old_timeout)

  md5 <- unname(tools::md5sum(zip_file))
  if (!identical(md5, zip_md5)) {
    stop("MD5 checksum mismatch (got ", md5, ", expected ", zip_md5, ").", call. = FALSE)
  }
  message("MD5 checksum OK")

  # The .mat file sits in a subfolder of the zip.
  entries <- unzip(zip_file, list = TRUE)$Name
  mat_entry <- entries[basename(entries) == mat_name]
  if (!length(mat_entry)) stop(mat_name, " not found in the zip file.", call. = FALSE)
  message("Extracting ", mat_entry[1])
  unzip(zip_file, files = mat_entry[1], exdir = tmp)
  unlink(zip_file)
  mat_file <- file.path(tmp, mat_entry[1])

  # Convert with the same script as the Docker build.
  status <- system2(file.path(R.home("bin"), "Rscript"),
                    shQuote(c(convert_script, mat_file, out_dir)))
  if (status != 0) stop("prepare_data.R failed.", call. = FALSE)
}, finally = {
  message("Removing downloaded files")
  unlink(tmp, recursive = TRUE)
})

message("Done. Data written to ", normalizePath(out_dir))
