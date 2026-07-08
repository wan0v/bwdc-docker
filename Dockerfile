FROM debian:bookworm-slim

# Version des Bitwarden Directory Connector CLI (bwdc).
# Aktuelle Releases: https://github.com/bitwarden/directory-connector/releases
# Asset-Name dort ist "bwdc-linux-<VERSION>.zip"
ARG BWDC_VERSION=2026.4.0

RUN apt-get update && \
    apt-get install -y --no-install-recommends \
        curl \
        unzip \
        jq \
        ca-certificates \
        tzdata && \
    rm -rf /var/lib/apt/lists/*

# bwdc-Binary + zugehöriges natives .node-Modul herunterladen.
# Beide Dateien müssen im selben Verzeichnis liegen.
RUN mkdir -p /opt/bwdc && \
    curl -fsSL -o /tmp/bwdc-linux.zip \
        "https://github.com/bitwarden/directory-connector/releases/download/v${BWDC_VERSION}/bwdc-linux-${BWDC_VERSION}.zip" && \
    unzip -q /tmp/bwdc-linux.zip -d /opt/bwdc && \
    rm /tmp/bwdc-linux.zip && \
    chmod +x /opt/bwdc/bwdc

ENV PATH="/opt/bwdc:${PATH}"

# Keychain/D-Bus gibt es im Container nicht -> Secrets landen (leider nur)
# plaintext in data.json. Für Produktivbetrieb: Volume entsprechend absichern.
ENV BITWARDENCLI_CONNECTOR_PLAINTEXT_SECRETS=true
ENV BITWARDENCLI_CONNECTOR_APPDATA_DIR=/data

RUN useradd -m -u 1000 -d /home/bwdc bwdc && \
    mkdir -p /data && \
    chown -R bwdc:bwdc /data /home/bwdc

COPY entrypoint.sh /entrypoint.sh
RUN chmod +x /entrypoint.sh

USER bwdc
WORKDIR /home/bwdc
VOLUME ["/data"]

ENTRYPOINT ["/entrypoint.sh"]
