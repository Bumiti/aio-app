# syntax=docker/dockerfile:1
FROM alpine:3.23 AS web
# The web bundle is built from the source commit recorded on its release tag.
ADD --checksum=sha256:94b266e974122444318c9b63e2ae6a1566b669ea35579a362ca9221d1442f810 https://github.com/Bumiti/aio-app/releases/download/web-fd9c00f/Bumiti-Web.tar.gz /tmp/bumiti-web.tar.gz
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
