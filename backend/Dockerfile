FROM debian:bookworm-slim AS web
RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates curl git gzip unzip xz-utils zip \
    && rm -rf /var/lib/apt/lists/*
RUN git clone --depth 1 --branch 3.50.3 https://github.com/flutter/flutter.git /opt/flutter
ENV PATH="/opt/flutter/bin:$PATH"
ENV CI=true
# BuildKit may run with remapped UIDs; SDK archives contain vendor file owners.
ENV TAR_OPTIONS=--no-same-owner
WORKDIR /web-src
COPY pubspec.yaml pubspec.lock ./
COPY lib/ lib/
COPY web/ web/
COPY assets/sample_expenses.json assets/
RUN flutter pub get --enforce-lockfile \
    && flutter build web --release --no-pub --no-web-resources-cdn --dart-define=BUMITI_HOSTED_WEB=true

FROM mcr.microsoft.com/dotnet/sdk:10.0 AS build
WORKDIR /src
COPY backend/Bumiti.Api/Bumiti.Api.csproj backend/Bumiti.Api/
RUN dotnet restore backend/Bumiti.Api/Bumiti.Api.csproj
COPY backend/Bumiti.Api/ backend/Bumiti.Api/
RUN dotnet publish backend/Bumiti.Api/Bumiti.Api.csproj -c Release --no-restore -o /app

FROM mcr.microsoft.com/dotnet/aspnet:10.0
WORKDIR /app
COPY --from=build /app .
COPY --from=web /web-src/build/web ./wwwroot/
ENV ASPNETCORE_HTTP_PORTS=8080
EXPOSE 8080
USER $APP_UID
ENTRYPOINT ["dotnet", "Bumiti.Api.dll"]
