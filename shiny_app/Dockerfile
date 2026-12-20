# SC Gene Browser (web) for SciLifeLab Serve.
# Build:  docker build --platform linux/amd64 -t <dockerhub-user>/de-faria-et-al-genebrowser:v1.0.0 .
# Run:    docker run --rm -p 3838:3838 <dockerhub-user>/de-faria-et-al-genebrowser:v1.0.0
#
# R packages are installed with renv from renv.lock (exact versions). The base
# images use the R version recorded in renv.lock (4.4.0).

# Install packages as pre-built Ubuntu 22.04 binaries from Posit Package Manager
# (same versions as in renv.lock, but no compiling).
ARG RENV_REPO=https://packagemanager.posit.co/cran/__linux__/jammy/latest

# --- Stage 1: download the published data from Zenodo -------------------------
# Zenodo record 25457836 (doi:10.5281/zenodo.25457836). The download uses a
# current curl image because Zenodo refuses (403 "unusual traffic") the older
# curl of Ubuntu 22.04 that the R images below come with.
FROM curlimages/curl:8.11.1 AS download
WORKDIR /tmp
RUN curl -fsSL -o data.zip \
        "https://zenodo.org/records/25457836/files/deFaria_Carballo_Capitan_data.zip?download=1" \
    && echo "84ab0fd6f9cf8b9bb2041b0c15efde23  data.zip" | md5sum -c -

# --- Stage 2: convert the data for the app -------------------------------------
FROM rocker/r-ver:4.4.0 AS data
ARG RENV_REPO
ENV RENV_CONFIG_REPOS_OVERRIDE=${RENV_REPO}

RUN apt-get update && apt-get install -y --no-install-recommends \
        libhdf5-dev unzip ca-certificates \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /build
COPY renv.lock .
RUN Rscript -e 'install.packages("renv")' \
    && Rscript -e 'renv::restore(lockfile = "renv.lock", packages = c("R.matlab", "hdf5r"), prompt = FALSE)'

COPY app/scripts/prepare_data.R .
COPY --from=download /tmp/data.zip .
# The zip holds the .mat file in a subfolder.
RUN unzip -q data.zip \
    && Rscript prepare_data.R deFaria_Carballo_Capitan_data/deFaria_Carballo_Capitan_data.mat data \
    && rm -rf data.zip deFaria_Carballo_Capitan_data

# --- Stage 3: Shiny Server with the app ---------------------------------------
FROM rocker/shiny:4.4.0
ARG RENV_REPO
ENV RENV_CONFIG_REPOS_OVERRIDE=${RENV_REPO}

RUN apt-get update && apt-get install -y --no-install-recommends \
        curl ca-certificates libhdf5-dev libuv1-dev libssl-dev \
    && rm -rf /var/lib/apt/lists/*

# Recreate the R environment with renv (as in the SciLifeLab Serve template)
RUN Rscript -e 'install.packages("renv")'
COPY renv.lock /srv/shiny-server/renv.lock
RUN Rscript -e 'setwd("/srv/shiny-server/"); renv::restore(prompt = FALSE)'

# Copy the app files (the app folder becomes the Shiny Server site root, so no
# "Path to site_dir" setting is needed on Serve), then the converted data.
RUN rm -rf /srv/shiny-server/*
COPY app/ /srv/shiny-server/
COPY --from=data /build/data /srv/shiny-server/data

# Our own Shiny Server configuration instead of the image default (one app at
# the base URL, no directory listing).
COPY shiny-server.conf /etc/shiny-server/shiny-server.conf

# SciLifeLab Serve requires the app to run as user "shiny" with UID 999
# (rocker/shiny:4.4.0 already uses 999; this keeps it so if the base image changes).
RUN if id -u shiny >/dev/null 2>&1; then usermod -u 999 shiny; else useradd -u 999 -m shiny; fi \
    && chown -R shiny:shiny /srv/shiny-server /var/lib/shiny-server /var/log/shiny-server
USER shiny

EXPOSE 3838
CMD ["/usr/bin/shiny-server"]
