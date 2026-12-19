# syntax=docker/dockerfile:1
FROM alpine:3.23 AS web
# The web bundle is built from the source commit recorded on its release tag.
ADD --checksum=sha256:e6ae979eca1803ace952c568727d8f9fc9a28f50b6d72392d0905701d83d9ed0 https://github.com/Bumiti/aio-app/releases/download/v2.0.4/All-in-one-Web-2.0.4.tar.gz /tmp/bumiti-web.tar.gz
RUN mkdir /web && tar -xzf /tmp/bumiti-web.tar.gz -C /web && test -f /web/index.html

FROM mcr.microsoft.com/dotnet/sdk:10.0 AS build
WORKDIR /src
COPY backend/Bumiti.Api/Bumiti.Api.csproj backend/Bumiti.Api/
RUN dotnet restore backend/Bumiti.Api/Bumiti.Api.csproj
COPY backend/Bumiti.Api/ backend/Bumiti.Api/
RUN dotnet publish backend/Bumiti.Api/Bumiti.Api.csproj -c Release --no-restore -o /app

FROM node:22-bookworm-slim AS music-node

FROM mcr.microsoft.com/dotnet/aspnet:10.0
WORKDIR /app
RUN apt-get update \
    && apt-get install -y --no-install-recommends ffmpeg python3 python3-venv \
    && python3 -m venv /opt/music \
    && /opt/music/bin/pip install --no-cache-dir 'yt-dlp[default]==2026.12.12' \
    && rm -rf /var/lib/apt/lists/*
COPY --from=music-node /usr/local/bin/node /usr/local/bin/node
COPY --from=build /app .
COPY --from=web /web/ ./wwwroot/
ENV ASPNETCORE_HTTP_PORTS=8080
ENV Music__Downloader=/opt/music/bin/yt-dlp
EXPOSE 8080
USER $APP_UID
ENTRYPOINT ["dotnet", "Bumiti.Api.dll"]
