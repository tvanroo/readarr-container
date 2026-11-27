FROM --platform=$BUILDPLATFORM node:22-bookworm@sha256:7c400d78797d8cbe3f6bb21d2227b86af4cd24b0014cc9f62ff989cc16de988e AS frontend
WORKDIR /source
COPY package.json yarn.lock .yarnrc ./
RUN yarn install --frozen-lockfile --non-interactive --network-timeout 120000
COPY frontend/ frontend/
COPY tsconfig.json ./
RUN yarn build --env production

FROM --platform=$BUILDPLATFORM mcr.microsoft.com/dotnet/sdk:6.0-bookworm-slim@sha256:43b7b0469f4565201bc18bae6a8bb49a0336181c7dee7d7747b86ffe0fa63986 AS backend
WORKDIR /source
COPY src/ src/
ARG TARGETARCH
ARG READARR_VERSION=0.4.19.2812
RUN case "$TARGETARCH" in \
        amd64) runtime=linux-x64 ;; \
        arm64) runtime=linux-arm64 ;; \
        *) echo "Unsupported architecture: $TARGETARCH" >&2; exit 1 ;; \
    esac \
    && dotnet publish src/NzbDrone.Console/Readarr.Console.csproj \
        --configuration Release --framework net6.0 --runtime "$runtime" \
        --self-contained true --output /build/bin \
        -p:RuntimeIdentifiers="$runtime" \
        -p:EnableAnalyzers=false \
        -p:EnableSourceControlManagerQueries=false \
        -p:EnableSourceLink=false \
        -p:AssemblyVersion="$READARR_VERSION" \
    && printf 'PackageVersion=%s\nPackageAuthor=tvanroo\nUpdateMethod=Docker\n' \
        "$READARR_VERSION" > /build/package_info

FROM mcr.microsoft.com/dotnet/runtime-deps:6.0.36-bookworm-slim@sha256:fc3f8b16cbd73985fadd1d8fd86b12e1b939767454a832f67cf896bfd94fff56
ARG READARR_VERSION=0.4.19.2812
LABEL org.opencontainers.image.title="Readarr" \
      org.opencontainers.image.source="https://github.com/tvanroo/readarr-container" \
      org.opencontainers.image.version="$READARR_VERSION"
WORKDIR /opt/readarr/bin
COPY --from=backend /build/ /opt/readarr/
COPY --from=frontend /source/_output/UI/ ./UI/
COPY LICENSE.md /opt/readarr/LICENSE.md
RUN install -d -o 99 -g 100 /config
ENV HOME=/config
USER 99:100
VOLUME ["/config"]
EXPOSE 8787
ENTRYPOINT ["/opt/readarr/bin/Readarr", "-nobrowser", "-data=/config"]
