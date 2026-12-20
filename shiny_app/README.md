# SC Gene Browser (web version)

An R Shiny version of the Matlab [SC_GeneBrowser](../Matlab) for browsing the scRNA-seq data
from *Hierarchical organization of pelvic nociceptive pathways revealed by activity labeling*.
It is hosted on [SciLifeLab Serve](https://serve.scilifelab.se), with a layout modelled on
[ShinyCell](https://github.com/SGDDNB/ShinyCell) apps.

**Use the app online:** <https://de-faria-et-al-genebrowser.serve.scilifelab.se/>
(DOI: [10.82595/scilifelab.fnjt5-8b631](https://doi.org/10.82595/scilifelab.fnjt5-8b631))

The app was built with the help of Anthropic's Claude model Opus 5.5, with the aim of
reproducing the functionality of the Matlab SC_GeneBrowser as closely as possible.

| Tab | What it does | Matlab equivalent |
|---|---|---|
| UMAP explorer | Two side-by-side UMAP panels. Each panel can show normalized expression, raw counts, CaMPARI red/green/ratio, Louvain clusters, stimulus groups or cell area, for all cells, control cells or one stimulus ensemble. Includes autoscale/manual scaling, colour maps (including a custom two-colour map), face/rim markers, negatives in grey, marker size and PDF/PNG export. | Main window + figure windows ("New figure" → second panel) |
| Expression per cluster | Dot, violin and box-and-whisker plots of normalized and raw expression per cluster, with a configurable cluster order and a statistics table (Q1/median/Q3) exported as CSV. | "Graph gene expression per class" |
| About | Article, instructions, cluster and stimulus legend, links. | QuickStart |

Plots update as soon as an input changes, so the app has no "GO!" button.

## Data

The app uses the published Matlab variable
([Zenodo 10.5281/zenodo.25457836](https://doi.org/10.5281/zenodo.25457836)), converted by
[app/scripts/prepare_data.R](app/scripts/prepare_data.R) into
`app/data/`:

- `data/cells.rds`: UMAP coordinates, cluster, stimulus, CaMPARI intensities and area for each cell
- `data/genes.rds`: gene names
- `data/expr.h5`: normalized and raw matrices (about 105 MB). Each gene is stored as its own chunk, so the app reads one gene at a time and uses little memory.

`data/` is not committed to git, and `.dockerignore` keeps it out of the Docker build, which
downloads and converts the data itself.

## Folder layout

The layout follows the [SciLifeLab Serve Shiny guide](https://serve.scilifelab.se/docs/application-hosting/shiny/):

```
shiny_app/
├── Dockerfile
├── shiny-server.conf         # Shiny Server configuration, copied into the image
├── renv.lock
└── app/                      # the app; copied to /srv/shiny-server/ in the image
    ├── app.R
    ├── R/                    # helper code, loaded automatically by Shiny
    ├── www/                  # logo and stylesheet
    ├── scripts/
    │   ├── prepare_data.R          # converts the Matlab file (used by the Docker build)
    │   └── prepare_data_locally.R  # downloads and converts the data for running from source
    └── data/                 # created by the scripts above (not in git)
```

## Run locally

Requires R ≥ 4.4. The exact package versions are recorded in [renv.lock](renv.lock)
(`shiny`, `ggplot2`, `scales`, `hdf5r`, `DT`, `shinycssloaders`, and `R.matlab` for data
preparation, plus their dependencies). To install them, run this from `shiny_app/`:

```r
install.packages("renv")
renv::restore(lockfile = "renv.lock")
```

After adding or updating packages, regenerate the lock file with
`renv::snapshot(type = "implicit", lockfile = "renv.lock")`.

### Add the data

The data is not in the repository. The app reads it from `app/data/`, which must contain
`cells.rds`, `genes.rds` and `expr.h5`. To create these files, use
[app/scripts/prepare_data_locally.R](app/scripts/prepare_data_locally.R). It downloads the data
from Zenodo (about 180 MB), checks its MD5 checksum, converts it with `prepare_data.R` and
deletes the downloaded files at the end.

1. Open `app/scripts/prepare_data_locally.R` and set the output folder at the top of the script.
   The path is relative to the `scripts/` folder, so for the folder the app reads from use

   ```r
   out_dir <- "../data"
   ```

   The default, `"data"`, writes to `app/scripts/data/` instead; move the three files to
   `app/data/` afterwards if you keep it.

2. Run the script, either from a terminal (from any folder):

   ```bash
   Rscript shiny_app/app/scripts/prepare_data_locally.R
   ```

   or in RStudio with the script open: click **Source** (or select all lines and click **Run**).

The script never overwrites existing data files. If the output folder already contains
`cells.rds`, `genes.rds` or `expr.h5`, it stops with an error; delete the old files first to
create new ones in the same folder.

To do the same steps by hand: download `deFaria_Carballo_Capitan_data.zip` from
[Zenodo](https://doi.org/10.5281/zenodo.25457836), unzip it, and run from `shiny_app/app`

```bash
Rscript scripts/prepare_data.R path/to/deFaria_Carballo_Capitan_data/deFaria_Carballo_Capitan_data.mat data
```

### Start the app

```bash
cd shiny_app/app
Rscript -e 'shiny::runApp(".", port = 3838)'   # open http://localhost:3838
```

## Docker / SciLifeLab Serve

```bash
cd shiny_app
docker build --platform linux/amd64 -t <dockerhub-user>/de-faria-et-al-genebrowser:v1.0.0 .
docker run --rm -p 3838:3838 <dockerhub-user>/de-faria-et-al-genebrowser:v1.0.0   # open http://localhost:3838
docker push <dockerhub-user>/de-faria-et-al-genebrowser:v1.0.0
```

The Dockerfile installs the R packages from `renv.lock` with `renv::restore()`, as in the
SciLifeLab Serve template. It uses the R version recorded in the lock file (4.4.0).
It also downloads the data from Zenodo, checks its MD5 checksum and converts it. The
download runs in a separate stage with a current `curl` image, because Zenodo refuses the
older `curl` of Ubuntu 22.04 that the R images come with.
The final image runs Shiny Server on port 3838 as the non-root user `shiny` (UID 999), as
SciLifeLab Serve requires. [shiny-server.conf](shiny-server.conf) replaces the image's default
Shiny Server configuration: it serves the app at the base URL without a directory listing, and
keeps the R process running for 5 minutes after the last visitor leaves. The app has no file
uploads, so no upload size limit needs to be set.

To publish on Serve: create a project, then add a **Shiny App** with
- Image: `<dockerhub-user>/de-faria-et-al-genebrowser:v1.0.0`. Use a new tag for every update (a version number or a date such as `20261220`), never `latest`, and keep the image public on Docker Hub. A tag that has been deployed cannot be reused.
- Path to site_dir: leave empty (the app is in `/srv/shiny-server/`, the default).
- Port: `3838`
- Permission: *Public*. This gives the app a DOI.
- A title, description and keywords for the citation, and the source code URL (the public GitHub repository).

The default Serve resources (2 vCPU, 4 GB RAM) are more than enough. One R process uses about 250 MB.
