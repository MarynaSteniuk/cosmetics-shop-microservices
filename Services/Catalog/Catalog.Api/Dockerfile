# Лаб. 10: багатоетапний образ catalog-api. Збірка з кореня репозиторію:
#   docker build -t catalog-api:v1 -f Services/Catalog/Catalog.Api/Dockerfile .

# Етап 1: збірка в образі SDK. Спершу копіюються лише .csproj і виконується restore —
# цей шар кешується, і при зміні коду NuGet-залежності не завантажуються заново.
FROM mcr.microsoft.com/dotnet/sdk:10.0 AS build
WORKDIR /src
COPY ["Services/Catalog/Catalog.Api/Catalog.Api.csproj", "Services/Catalog/Catalog.Api/"]
COPY ["Services/Catalog/Catalog.Bll/Catalog.Bll.csproj", "Services/Catalog/Catalog.Bll/"]
COPY ["Services/Catalog/Catalog.Dal/Catalog.Dal.csproj", "Services/Catalog/Catalog.Dal/"]
COPY ["Services/Catalog/Catalog.Domain/Catalog.Domain.csproj", "Services/Catalog/Catalog.Domain/"]
COPY ["Platform.ServiceDefaults/Platform.ServiceDefaults.csproj", "Platform.ServiceDefaults/"]
COPY ["Platform.EventBus/Platform.EventBus.csproj", "Platform.EventBus/"]
RUN dotnet restore "Services/Catalog/Catalog.Api/Catalog.Api.csproj"
COPY . .
WORKDIR "/src/Services/Catalog/Catalog.Api"
RUN dotnet build "Catalog.Api.csproj" -c Release -o /app/build --no-restore

# Етап 2: публікація
FROM build AS publish
RUN dotnet publish "Catalog.Api.csproj" -c Release -o /app/publish --no-restore /p:UseAppHost=false

# Етап 3: фінальний образ лише з runtime ASP.NET Core (~200 МБ замість ~800 МБ SDK); слухає порт 8080
FROM mcr.microsoft.com/dotnet/aspnet:10.0 AS final
WORKDIR /app
EXPOSE 8080
COPY --from=publish /app/publish .
ENTRYPOINT ["dotnet", "Catalog.Api.dll"]
