# Update the readable tag, index digest, and platforms together using the controlled process in CONTRIBUTING.md.
# Platforms: linux/amd64, linux/arm64
FROM golang:1.27.5-alpine3.24@sha256:b06f2e2c1335c73a9a528db388690cf5190e2d93d1352bfe962ddd2cfc21b968 AS build
WORKDIR /src
COPY go.mod go.sum ./
RUN go mod download
COPY *.go .
COPY cmd/healthcheck ./cmd/healthcheck
RUN mkdir /data && chown 65532:65532 /data
RUN CGO_ENABLED=0 go build -ldflags="-s -w" -o /relay .
RUN CGO_ENABLED=0 go build -ldflags="-s -w" -o /healthcheck ./cmd/healthcheck

FROM scratch
ARG VERSION=dev
ARG REVISION=unknown
ARG BUILD_DATE=unknown
COPY --from=build /etc/ssl/certs/ca-certificates.crt /etc/ssl/certs/
COPY --from=build /relay /relay
COPY --from=build /healthcheck /healthcheck
COPY --from=build --chown=65532:65532 /data /data
LABEL org.opencontainers.image.title="Pleazyng Relay" \
      org.opencontainers.image.description="Pleazyng authentication and artifact relay service" \
      org.opencontainers.image.source="https://github.com/snapetech-org/pleazyng" \
      org.opencontainers.image.version="$VERSION" \
      org.opencontainers.image.revision="$REVISION" \
      org.opencontainers.image.created="$BUILD_DATE" \
      org.opencontainers.image.licenses="GPL-3.0-only"
VOLUME /data
EXPOSE 8080
ENV GOMEMLIMIT=64MiB
USER 65532:65532
ENTRYPOINT ["/relay"]
HEALTHCHECK --interval=30s --timeout=3s --start-period=5s --retries=3 CMD ["/healthcheck"]
