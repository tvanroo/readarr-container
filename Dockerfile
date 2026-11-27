FROM --platform=$BUILDPLATFORM node:22-bookworm@sha256:7c400d78797d8cbe3f6bb21d2227b86af4cd24b0014cc9f62ff989cc16de988e AS frontend
WORKDIR /source
COPY package.json yarn.lock .yarnrc ./
RUN yarn install --frozen-lockfile --non-interactive --network-timeout 120000
COPY frontend/ frontend/
COPY tsconfig.json ./
RUN yarn build --env production

FROM --platform=$BUILDPLATFORM node:22-bookworm@sha256:7c400d78797d8cbe3f6bb21d2227b86af4cd24b0014cc9f62ff989cc16de988e AS sdk
ARG BUILDARCH
RUN case "$BUILDARCH" in \
        amd64) sdk_arch=x64; sha=04395f991ab50e4755ce1ae53e23592a7420b71b82160883bae3194dd1dfd5dcaed78743e4e0b4dd51ea43c49ec84b5643630707b3854f1471265dc98490d2f9 ;; \
        arm64) sdk_arch=arm64; sha=cb8454865ecb99ce557bd0a5741d3dc84657a45ea00f9b2a0f0593e94e4e661e898a5690df90cf0175bf5982973c19985a168998aaa975b7ac7a3bef2ecd05d2 ;; \
        *) echo "Unsupported build architecture: $BUILDARCH" >&2; exit 1 ;; \
    esac \
    && curl --fail --silent --show-error --location --retry 3 \
        "https://builds.dotnet.microsoft.com/dotnet/Sdk/6.0.428/dotnet-sdk-6.0.428-linux-$sdk_arch.tar.gz" \
        --output /tmp/dotnet-sdk.tar.gz \
    && echo "$sha  /tmp/dotnet-sdk.tar.gz" | sha512sum --check \
    && mkdir -p /opt/dotnet \
    && tar -xzf /tmp/dotnet-sdk.tar.gz -C /opt/dotnet \
    && rm /tmp/dotnet-sdk.tar.gz

FROM --platform=$BUILDPLATFORM node:22-bookworm@sha256:7c400d78797d8cbe3f6bb21d2227b86af4cd24b0014cc9f62ff989cc16de988e AS backend
COPY --from=sdk /opt/dotnet/ /opt/dotnet/
ENV DOTNET_ROOT=/opt/dotnet PATH=/opt/dotnet:$PATH DOTNET_CLI_TELEMETRY_OPTOUT=1
WORKDIR /source
COPY src/ src/
COPY Logo/64.png Logo/64.png
ARG TARGETARCH
ARG READARR_VERSION=0.4.19.2812
RUN --mount=type=cache,target=/root/.nuget/packages \
    case "$TARGETARCH" in \
        amd64) runtime=linux-x64 ;; \
        arm64) runtime=linux-arm64 ;; \
        *) echo "Unsupported architecture: $TARGETARCH" >&2; exit 1 ;; \
    esac \
    && set -- --configuration Release --framework net6.0 --runtime "$runtime" \
        --output /build/bin -p:RuntimeIdentifiers="$runtime" \
        -p:EnableAnalyzers=false -p:EnableNETAnalyzers=false \
        -p:EnableSourceControlManagerQueries=false \
        -p:EnableSourceLink=false -p:SentryUploadSymbols=false \
        -p:AssemblyVersion="$READARR_VERSION" \
    && dotnet publish src/NzbDrone.Mono/Readarr.Mono.csproj --self-contained false "$@" \
    && dotnet publish src/NzbDrone.Console/Readarr.Console.csproj --self-contained true "$@" \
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
RUN apt-get update \
    && apt-get install -y --no-install-recommends libsqlite3-0 \
    && rm -rf /var/lib/apt/lists/* \
    && install -d -o 99 -g 100 /config
ENV HOME=/config
USER 99:100
VOLUME ["/config"]
EXPOSE 8787
ENTRYPOINT ["/opt/readarr/bin/Readarr", "-nobrowser", "-data=/config"]
