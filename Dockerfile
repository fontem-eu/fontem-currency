# fontem-currency: daily exchange rates + EUR conversion.
#
# Built like the other Python services: a venv made in Chainguard's -dev
# image, copied into the distroless runtime (no shell, no package manager),
# pip removed. The bases are pinned by digest (Renovate keeps them current).
# Dependencies come from pyproject.toml; this file used to pin its own older
# versions (fastapi 0.118, uvicorn 0.37), so the image never ran what
# pyproject declared.
FROM cgr.void42.internal/chainguard/python:latest-dev@sha256:b00f13b4fa2adacf63ae845c9189b0d124577fb3e00fc90cbe0190bb6bd9f5c3 AS build
USER root
ENV PIP_INDEX_URL=https://nexus.void42.internal/repository/pypi-proxy/simple/ \
    PIP_TRUSTED_HOST=nexus.void42.internal
COPY void42-ca.crt /tmp/void42-ca.crt
RUN cat /tmp/void42-ca.crt >> /etc/ssl/certs/ca-certificates.crt
RUN python -m venv /venv
ENV PATH="/venv/bin:$PATH"
WORKDIR /build
COPY pyproject.toml ./
COPY src/ ./src/
RUN pip install --no-cache-dir . \
 && pip uninstall -y pip \
 && mkdir -p /out/srv/currency-data

FROM cgr.void42.internal/chainguard/python:latest@sha256:a60f60d6c19d4a9244ad739fbab8927df8f885a7779bfb160f842d7970a7a334
WORKDIR /app
COPY --from=build /venv /venv
COPY --from=build /etc/ssl/certs/ca-certificates.crt /etc/ssl/certs/ca-certificates.crt
COPY --from=build /out/srv/currency-data /srv/currency-data
ENV PATH="/venv/bin:$PATH" \
    SSL_CERT_FILE=/etc/ssl/certs/ca-certificates.crt \
    REQUESTS_CA_BUNDLE=/etc/ssl/certs/ca-certificates.crt \
    PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    CURRENCY_DATA_DIR=/srv/currency-data
# The chart runs the pods as uid 999, the owner of the existing rates on NFS.
USER 65532
EXPOSE 8080
# The package is installed in the venv (pyproject: packages "src*"), so
# `python -m src.api.app` and the loader CronJob's `python -m
# src.loader.load` import it from there.
ENTRYPOINT ["/venv/bin/python", "-m", "uvicorn", "src.api.app:app", "--host", "0.0.0.0", "--port", "8080"]
