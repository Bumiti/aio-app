# syntax=docker/dockerfile:1
FROM alpine:3.23 AS web
# The web bundle is built from the source commit recorded on its release tag.
ADD --checksum=sha256:5e347d91ea107033fbbb253f68add5c114b8634e12723460221e4c556ad35687 https://github.com/Bumiti/aio-app/releases/download/v1.5.0/All-in-one-Web-1.5.0.tar.gz /tmp/bumiti-web.tar.gz
RUN mkdir /web && tar -xzf /tmp/bumiti-web.tar.gz -C /web && test -f /web/index.html

FROM mcr.microsoft.com/dotnet/sdk:10.0 AS build
WORKDIR /src
COPY backend/Bumiti.Api/Bumiti.Api.csproj backend/Bumiti.Api/
RUN dotnet restore backend/Bumiti.Api/Bumiti.Api.csproj
COPY backend/Bumiti.Api/ backend/Bumiti.Api/
RUN dotnet publish backend/Bumiti.Api/Bumiti.Api.csproj -c Release --no-restore -o /app

FROM mcr.microsoft.com/dotnet/aspnet:10.0
WORKDIR /app
COPY --from=build /app .
COPY --from=web /web/ ./wwwroot/
ENV ASPNETCORE_HTTP_PORTS=8080
EXPOSE 8080
USER $APP_UID
ENTRYPOINT ["dotnet", "Bumiti.Api.dll"]
