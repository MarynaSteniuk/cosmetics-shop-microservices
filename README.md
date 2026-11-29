# Cosmetics Shop

## 1. Лаб. 01. Бази даних трьох мікросервісів

### 1.1. Опис предметної області
Cosmetics Shop — інтернет-магазин доглядової косметики. Покупець шукає засіб під свій тип шкіри (суха, жирна, комбінована, чутлива), дивиться склад і спосіб застосування, купує з промокодом, а після використання пише відгук. Менеджер магазину веде каталог брендів і категорій та проводить замовлення через усі статуси аж до відправлення.

Система поділена на три контексти, у кожного своя база: замовлення (CosmeticsOrdersDb), каталог (CosmeticsCatalogDb) і відгуки (cosmetics_reviews). Які сутності належать кожному контексту — у docs/architecture.md, агрегати — у docs/aggregates.md.

### 1.2. Технологія зберігання для кожного контексту
Проєкт №1 — замовлення, CosmeticsOrdersDb: SQL Server, доступ через ADO.NET і Dapper.
У замовлення є чіткий ланцюжок статусів, і кожен крок має виконатися повністю або не виконатися зовсім. Тому логіка винесена в збережувані процедури: usp_ChangeOrderStatus у транзакції перевіряє, чи дозволений перехід, а під час підтвердження наявності одразу списує товар зі складу. Поле RowVersion не дає двом менеджерам непомітно перезаписати зміни одне одного.

Проєкт №2 — каталог, CosmeticsCatalogDb: SQL Server, EF Core (Code First).
Каталог складається з довідників і таблиць, прив'язаних до товару, а бізнес-логіки в ньому мало. Тут є всі три види зв'язків: бренд і його товари (1:N), товар і його склад, об'єм, тип шкіри (1:1), товари й категорії через ProductCategories з датою додавання (M:N). У Лаб. 03 зв'язки буде описано у Fluent API, бренди й категорії задано через HasData, а кожну зміну таблиць оформлено міграцією.

Проєкт №3 — відгуки, cosmetics_reviews: MongoDB.
Відгуки на косметику дуже різні: хтось додає фото чи відео, хтось пише, скільки тижнів користувався засобом, хтось лише ставить оцінку. Документи дозволяють зберігати це без порожніх колонок. Тип шкіри автора та відповіді на відгук потрібні щоразу, коли відгук показується, тому вони лежать усередині документа. Обговорення може розростися до сотень повідомлень, тому повідомлення зберігаються в окремій колекції, а в самому обговоренні лишаються тільки останні два-три. Назва товару скопійована у відгук, щоб сторінка відгуків не залежала від Каталогу.

### 1.3. Таблиця політики дублювання даних
| Поле | Де зберігається | Джерело (власник даних) | Політика узгодженості |
|---|---|---|---|
| OrderItems.ProductId | CosmeticsOrdersDb | Products у CosmeticsCatalogDb | звичайний стовпець з Id товару, FOREIGN KEY на іншу базу немає |
| OrderItems.ProductName, UnitPrice | CosmeticsOrdersDb | Products у CosmeticsCatalogDb | знімок: записується, коли товар додають у замовлення, і далі не змінюється |
| Products.Name, Price (локальний довідник) | CosmeticsOrdersDb | Products у CosmeticsCatalogDb | оновлюється, коли Каталог надсилає подію про зміну товару |
| reviews.productId, discussions.productId | cosmetics_reviews | Products у CosmeticsCatalogDb | число з Id товару, без зовнішнього ключа |
| reviews.productName, discussions.productName | cosmetics_reviews | Products у CosmeticsCatalogDb | оновлюється за подією про зміну товару з Каталогу |
| reviews.author.customerId | cosmetics_reviews | Customers у CosmeticsOrdersDb | Id покупця, без зовнішнього ключа |
| reviews.author.displayName, discussion_messages.author.displayName | cosmetics_reviews | Customers у CosmeticsOrdersDb | оновлюється за подією про зміну профілю покупця |

Змінювати ці поля має право лише база-власник, решта баз їх тільки читає. Товари мають однакові Id 1–8 в усіх трьох базах.

### 1.4. Як розгорнути бази
SQL-скрипти виконуються в SSMS: File → Open → File, потім Execute. Усі скрипти можна запускати повторно: таблиці не перестворюються, а seed перед вставкою перевіряє, чи запис уже є.

1.4.1. CosmeticsOrdersDb (Проєкт №1), строго в такому порядку:
1. db/p1/schema.sql — створює базу, таблиці, ключі, CHECK, DEFAULT, індекси, аудитні колонки, RowVersion і представлення vw_OrderSummary.
2. db/p1/procedures.sql — процедури usp_CreateOrder, usp_AddOrderItem, usp_GetOrderById, usp_UpdateOrderDetails, usp_ChangeOrderStatus, usp_SoftDeleteOrder.
3. db/p1/seed.sql — покупці, промокоди, товари й три замовлення (seed використовує процедури, тому йде останнім).
4. db/p1/002_confirm_order.sql — процедура usp_ConfirmOrder, додана в Лаб. 02 для підтвердження замовлення.

1.4.2. CosmeticsCatalogDb (Проєкт №2):
1. db/p2/schema.sql — база, таблиці, обмеження, індекси, представлення vw_ProductCatalog.
2. db/p2/seed.sql — бренди, категорії, товари зі складом і типом шкіри, прив'язки до категорій, зображення.

1.4.3. cosmetics_reviews (Проєкт №3), у PowerShell з кореня репозиторію:
```
mongosh db/p3/collections.js
mongosh db/p3/seed.js
```
Перший скрипт створює колекції з валідацією та індекси, другий наповнює їх. Приклади запитів і агрегацій — db/p3/queries.js.

Запити для перевірки баз — docs/checks.md, зміни схем — docs/migrations.md.

### 1.5. ERD-діаграми
Проєкт №1, CosmeticsOrdersDb:

![ERD_1DB](docs/ERD_1DB.png)

Проєкт №2, CosmeticsCatalogDb:

![ERD_2DB](docs/ERD_2DB.png)

## 2. Лаб. 02. Сервіс замовлень: тришарова архітектура на ADO.NET і Dapper

### 2.1. Схема рішення
```
Platform.slnx
├── Platform.AppHost/       Aspire: запускає orders-api і передає рядок підключення OrdersDb
└── Services/Orders/
    ├── Orders.Api/         контролери, Program.cs, обробка помилок (ProblemDetails), Swagger
    ├── Orders.Bll/         сервіси, DTO, профіль AutoMapper
    ├── Orders.Dal/         репозиторії (ADO.NET і Dapper), Unit of Work
    └── Orders.Domain/      моделі, доменні винятки
```
Залежності йдуть в один бік: Api → Bll → Dal → Domain.

### 2.2. Що потрібно для запуску
- .NET 10 SDK;
- SQL Server з базою CosmeticsOrdersDb, розгорнутою за розділом 1.4.1 (разом із 002_confirm_order.sql).

### 2.3. Запуск через Aspire
1. У Platform.AppHost/appsettings.json вказати свій сервер у ConnectionStrings:OrdersDb.
2. З кореня репозиторію:
   ```
   dotnet run --project Platform.AppHost
   ```
3. Відкрити посилання на Dashboard з консолі: orders-api і OrdersDb мають статус Running.
4. Відкрити адресу orders-api з Dashboard і дописати /swagger.

![Aspire Dashboard](docs/lab02-aspire.png)

![Aspire Dashboard: OrdersDb](docs/lab02-aspire-db.png)

![Swagger](docs/lab02-swagger.png)

### 2.4. Транзакції та рівень ізоляції
Unit of Work відкриває одне з'єднання на запит і одну транзакцію для всіх репозиторіїв. Рівень ізоляції ReadCommitted: вищі рівні (RepeatableRead, Serializable) дають менше аномалій читання, але більше блокувань і ризик deadlock. Таймаут команд 30 с. Створення й підтвердження замовлення виконуються в одній транзакції: якщо товару бракує, усі зміни відкочуються.

### 2.5. Приклади запитів
Порт беремо з Aspire Dashboard.
```bash
curl -k https://localhost:7206/api/products

curl -k https://localhost:7206/api/orders/2

curl -k -X POST https://localhost:7206/api/customers \
  -H "Content-Type: application/json" \
  -d '{"email":"obrien2@example.com","fullName":"Sinéad O'\''Brien","phone":"+353871234567"}'

curl -k -X POST https://localhost:7206/api/orders \
  -H "Content-Type: application/json" \
  -d '{"customerId":1,"shippingAddress":"вул. Головна, 10","city":"Чернівці","promoCode":"WELCOME10","items":[{"productId":3,"units":2},{"productId":5,"units":1}]}'

curl -k -X POST https://localhost:7206/api/orders/4/confirm

curl -k -X POST https://localhost:7206/api/orders/1/status \
  -H "Content-Type: application/json" \
  -d '{"status":"AwaitingValidation"}'

curl -k -X DELETE https://localhost:7206/api/orders/3
```
Помилки повертаються у форматі ProblemDetails: 400 (валідація), 404 (не знайдено), 409 (бізнес-конфлікт).


## 3. Лаб. 03. Сервіс каталогу: тришарова архітектура на EF Core

### 3.1. Схема рішення
```
Services/Catalog/
├── Catalog.Api/       контролери, Program.cs, обробка помилок (ProblemDetails), Serilog, Swagger, Dockerfile
├── Catalog.Bll/       сервіси, DTO, AutoMapper, валідатори FluentValidation, специфікації
├── Catalog.Dal/       CatalogDbContext, Configurations/, Migrations/, репозиторії, Unit of Work, Seeding/
└── Catalog.Domain/    сутності з бізнес-правилами, доменні винятки
```
Залежності йдуть в один бік: Api → Bll → Dal → Domain.

### 3.2. Що потрібно для запуску
- .NET 10 SDK і інструмент dotnet-ef (`dotnet tool install --global dotnet-ef`);
- SQL Server. Рядок підключення: Services/Catalog/Catalog.Api/appsettings.json, ключ ConnectionStrings:CatalogDb.

Схема створюється міграціями в окрему базу CosmeticsCatalogEfDb, тому скрипти db/p2 з Лаб. 01 не потрібні.

### 3.3. Міграції
З кореня репозиторію:
```
dotnet ef migrations add <Назва> --project Services/Catalog/Catalog.Dal --startup-project Services/Catalog/Catalog.Api --output-dir Migrations
dotnet ef database update --project Services/Catalog/Catalog.Dal --startup-project Services/Catalog/Catalog.Api
dotnet ef migrations script --project Services/Catalog/Catalog.Dal --startup-project Services/Catalog/Catalog.Api --idempotent --output Services/Catalog/Catalog.Dal/Migrations/InitialCreate.sql
```
Початкова міграція InitialCreate і згенерований SQL-скрипт лежать у Services/Catalog/Catalog.Dal/Migrations.

### 3.4. Запуск
```
dotnet run --project Services/Catalog/Catalog.Api
```
Під час старту застосунок сам застосовує міграції (MigrateAsync) і наповнює базу:
- бренди й категорії вставляє міграція через HasData з фіксованими Id;
- товари додає DbInitializer лише для тих SKU, яких ще немає, тому повторний запуск не створює дублікатів;
- сідінг не виконується в Production або при `Seeding:Enabled = false`.

Swagger: адреса з консолі (`Now listening on ...`) + /swagger.

![Swagger](docs/lab03-swagger.png)

### 3.5. Пагінація, фільтрація, сортування
GET /api/products приймає: page (від 1), pageSize (за замовчуванням 10, максимум 50), search, brandId, categoryId, skinType, minPrice, maxPrice, inStock, sortBy (name, price, stock, createdAt), sortDir (asc, desc). Фільтри, сортування і Skip/Take виконуються в SQL.

Метадані повертаються в тілі (items, totalCount, page, pageSize, totalPages, hasNext, hasPrevious) і в заголовках X-Total-Count, X-Total-Pages.

![Пагінація](docs/lab03-pagination.png)

### 3.6. Валідація і помилки
Прості правила — DataAnnotations на DTO, складні — валідатори FluentValidation, які викликаються явно в контролерах. Помилки валідації повертаються як ValidationProblemDetails (400). Інші помилки обробляє GlobalExceptionHandler у форматі ProblemDetails: EntityNotFoundException → 404, ValidationException → 400, ConflictException і DomainException → 409.

![Помилки валідації](docs/lab03-validation-400.png)

### 3.7. Логування
Serilog налаштовано в Program.cs і в секції Serilog файлу appsettings.json; рівні можна перевизначити змінними оточення (наприклад, `Serilog__MinimumLevel__Default=Warning`). Sink — консоль. Кожен запис містить CorrelationId (заголовок X-Correlation-Id), UserId і RequestPath. Рівень Information для Microsoft.EntityFrameworkCore.Database.Command показує SQL-запити: eager-завантаження товару виконує один запит, explicit-завантаження товарів категорії — два.

![SQL-лог Explicit Loading](docs/lab03-sql-explicit.png)


## 4. Лаб. 04. Сервіс відгуків: Clean Architecture, CQRS (MediatR) і MongoDB

### 4.1. Схема шарів
```
Services/Reviews/
├── Reviews.Domain/          сутності (Review, Discussion), value objects (Author, Rating, UsageDuration),
│                            інтерфейси репозиторіїв, доменні винятки; із зовнішніх пакетів лише MongoDB.Bson
├── Reviews.Application/     команди й запити MediatR, обробники, валідатори FluentValidation,
│                            Behaviors (Logging → Validation → Performance), IReviewQueries, AutoMapper
├── Reviews.Infrastructure/  MongoDbContext, BsonClassMap-мапінг, репозиторії, ReviewQueries,
│                            створення індексів, сідінг
└── Reviews.WebApi/          контролери (лише ISender), обробка помилок ProblemDetails, Program.cs, appsettings
```
Залежності спрямовані всередину: Application → Domain; Infrastructure → Application, Domain; WebApi → Application, Infrastructure (лише для реєстрації залежностей). Domain не посилається на жоден інший проєкт.

### 4.2. Що потрібно для запуску
- .NET 10 SDK;
- MongoDB на localhost:27017 з базою cosmetics_reviews, створеною скриптами db/p3 з Лаб. 01 (розділ 1.4.3). Якщо колекції порожні, сервіс сам наповнить їх під час старту.

### 4.3. Запуск
```
dotnet run --project Services/Reviews/Reviews.WebApi
```
Під час старту сервіс створює індекси (складений productId + createdAt, текстовий по title і text, унікальний «один відгук покупця на товар») і запускає сідінг лише для порожніх колекцій, тому повторний запуск не дублює дані. Swagger: адреса з консолі (`Now listening on ...`) + /swagger; стан підключення до MongoDB: /health.

Налаштування в секції MongoDb файлу Services/Reviews/Reviews.WebApi/appsettings.json (окремі значення в appsettings.Development.json, appsettings.Staging.json, appsettings.Production.json):
```json
"MongoDb": {
  "ConnectionString": "mongodb://localhost:27017/?maxPoolSize=50&serverSelectionTimeoutMS=5000",
  "DatabaseName": "cosmetics_reviews",
  "SeedData": true
}
```
У Production сідінг вимкнено (`SeedData: false`).

![Swagger](docs/lab04-swagger.png)

![Документ reviews у Compass](docs/lab04-compass-document.png)

![db.reviews.getIndexes()](docs/lab04-indexes.png)


## 5. Лаб. 05. Мікросервісна платформа на .NET Aspire: YARP Gateway, Aggregator, OpenTelemetry

### 5.1. Схема платформи
```
Platform.AppHost/          оркестрація: контейнери баз, сервіси, Aggregator, Gateway
Platform.ServiceDefaults/  Serilog, CorrelationId, OpenTelemetry, health checks, service discovery
Platform.ApiGateway/       YARP — єдина точка входу, http://localhost:5000
Platform.Aggregator/       повна картка замовлення з трьох сервісів
Services/Orders/           orders-api   (Лаб. 02, SQL Server, ADO.NET + Dapper)
Services/Catalog/          catalog-api  (Лаб. 03, SQL Server, EF Core)
Services/Reviews/          reviews-api  (Лаб. 04, MongoDB, Clean Architecture)
```
Клієнт → gateway → aggregator / orders-api / catalog-api / reviews-api → бази. Сервіси знаходять один одного за логічними іменами ресурсів AppHost (service discovery), а не за портами.

Ресурси AppHost:

| Ресурс | Що це |
|---|---|
| sql | контейнер SQL Server, том cosmetics-sql-data, порт 14333 |
| OrdersDb | база CosmeticsOrdersDb; при створенні виконуються скрипти db/p1 (schema, procedures, seed, 002_confirm_order) |
| CatalogDb | база CosmeticsCatalogEfDb; схему створюють міграції EF Core під час старту catalog-api |
| mongo | контейнер MongoDB, том cosmetics-mongo-data, порт 27018; при першому старті виконуються скрипти db/p3 |
| ReviewsDb | база cosmetics_reviews |
| orders-api, catalog-api, reviews-api | сервіси Лаб. 02–04 |
| aggregator | Platform.Aggregator |
| gateway | Platform.ApiGateway, фіксований порт 5000 |

Порядок запуску задано через WaitFor: бази → сервіси → aggregator → gateway.

### 5.2. Що потрібно для запуску
- .NET 10 SDK;
- запущений Docker Desktop (Engine running).

### 5.3. Запуск
Один раз задати пароль SQL Server у секретах AppHost (у коді його немає):
```
dotnet user-secrets set "Parameters:sql-password" "<складний пароль>" --project Platform.AppHost
```
Запустити всю платформу однією командою:
```
dotnet run --project Platform.AppHost
```
Посилання на Aspire Dashboard з'явиться в консолі (`Login to the dashboard at ...`). Перший запуск довший: Docker завантажує образи SQL Server і MongoDB. Коли всі ресурси мають статус Running, платформа готова. Дані зберігаються в томах і переживають перезапуск.

![Ресурси в Aspire Dashboard](docs/lab05-resources.png)

### 5.4. Запити через Gateway
Gateway: http://localhost:5000

| Шлях | Сервіс |
|---|---|
| /api/aggregator/** | aggregator |
| /api/orders/**, /api/customers/** | orders-api |
| /api/products/**, /api/categories/** | catalog-api |
| /api/reviews/**, /api/discussions/** | reviews-api |

```bash
curl -i http://localhost:5000/api/orders/1
curl -i "http://localhost:5000/api/products?page=1&pageSize=5"
curl -i "http://localhost:5000/api/reviews?productId=1"
curl -i http://localhost:5000/api/aggregator/orders/1/full
curl -i -H "X-Correlation-Id: demo-order-1" http://localhost:5000/api/aggregator/orders/1/full
```
Кожна відповідь містить заголовок X-Correlation-Id: Gateway генерує його або зберігає переданий клієнтом, і той самий ідентифікатор іде в усі сервіси ланцюжка.

Агрегувальний ендпоінт повертає картку замовлення: дані замовлення (orders-api), для кожної позиції — актуальні дані товару (catalog-api) і зведення відгуків (reviews-api), а також перелік warnings. Каталог і відгуки опитуються паралельно. Якщо один із них недоступний, відповідь лишається 200 з доступними даними й попередженням, наприклад "reviews-api is unavailable".

### 5.5. Спостереження в Dashboard
- Traces: trace запиту /api/aggregator/orders/1/full містить spans gateway → aggregator → orders-api, catalog-api і reviews-api з запитами до SQL Server і MongoDB; виклики catalog-api і reviews-api виконуються паралельно.
- Structured logs: фільтр CorrelationId == <значення із заголовка відповіді> показує логи всіх сервісів одного запиту з властивостями ServiceName, Environment, MachineName, TraceId, SpanId.

![Trace агрегувального запиту](docs/lab05-trace.png)

![Логи за одним CorrelationId](docs/lab05-logs-correlation.png)


## 6. Лаб. 06. gRPC-виклики та дворівневе кешування (Memory + Redis)

### 6.1. Що додано
- Redis в AppHost (ресурс `redis`, том `cosmetics-redis-data`); посилання на нього мають orders-api, catalog-api, reviews-api і aggregator.
- Дворівневий кеш у кожному сервісі (`Orders.Bll/Caching`, `Catalog.Bll/Caching`, `Reviews.Application/Caching`): L1 — `IMemoryCache` (SizeLimit, Size, sliding і absolute expiration), L2 — Redis через `IDistributedCache` (`AddRedisDistributedCache("redis")`), далі база даних.
- gRPC-контракти: `Services/Orders/Orders.Api/Protos/orders.proto`, `Services/Catalog/Catalog.Api/Protos/catalog.proto`, `Services/Reviews/Reviews.WebApi/Protos/reviews.proto`; gRPC-сервіси в папках `Grpc/` кожного Api.
- Aggregator викликає мікросервіси через типізовані gRPC-клієнти паралельно (`Task.WhenAll`) і кешує повну картку замовлення в Redis на 30 с.
- Серверний gRPC-interceptor у ServiceDefaults, клієнтський — в Aggregator; метрики кешу `cache.hits` / `cache.misses` (Meter `Cosmetics.Cache`, тег `cache.level` = L1 / L2).

### 6.2. Ключі кешу й TTL

| Ключ | L1 (пам'ять) | L2 (Redis) |
|---|---|---|
| `catalog:product:{id}` | 2 хв, sliding 1 хв | 10 хв |
| `catalog:categories:all` | 10 хв | 1 год |
| `catalog:category:{id}:products` | 1 хв, sliding 30 с | 5 хв |
| `orders:order:{id}` | 30 с, sliding 15 с | 2 хв |
| `orders:customer:{id}` | 20 с, sliding 10 с | 1 хв |
| `reviews:review:{id}` | 1 хв, sliding 30 с | 5 хв |
| `reviews:product:{id}:summary` | 1 хв | 5 хв |
| `aggregator:order:{id}:full` | — | 30 с |

L1 завжди коротший за L2. Після POST/PUT/DELETE пов'язані ключі видаляються одразу (картка, списки категорій, зведення відгуків, агрегована картка замовлення), причина записується в лог. Якщо Redis недоступний, сервіси працюють далі з пам'яттю й базою.

### 6.3. Запити
```bash
curl -i http://localhost:5000/api/products/1
curl -i http://localhost:5000/api/aggregator/orders/1/full
curl -i http://localhost:5000/api/aggregator/orders/1/full/grpc
curl -i http://localhost:5000/api/aggregator/orders/1/full/http
```
`/full` — основний ендпоінт (кеш Redis → gRPC), `/full/grpc` — gRPC без кешу, `/full/http` — HTTP-агрегація з Лаб. 05 без кешу; два останні потрібні для порівняння затримок.

### 6.4. Порівняння HTTP і gRPC
Тривалість агрегувального запиту `GET /api/aggregator/orders/1/full/http` і `.../full/grpc` у Traces Aspire Dashboard (без кешу агрегату; перший, «холодний» запит кожного типу не враховано):

| Транспорт | Заміри, мс | Середнє, мс |
|---|---|---|
| HTTP (Лаб. 05) | 22.24 · 24.53 · 21.46 | ≈ 22.7 |
| gRPC (Лаб. 06) | 13.66 · 23.16 · 12.77 · 21.69 | ≈ 17.8 |

gRPC-агрегація в середньому на ≈ 20 % швидша. Різниця дає два чинники: через HTTP Aggregator робить окремий запит до catalog-api і reviews-api на кожен товар замовлення (у trace 7 spans aggregator), а через gRPC — один пакетний виклик `GetProductsByIds` / `GetReviewsSummaryForProducts` (5 spans); крім того, gRPC мультиплексує всі виклики в одному з'єднанні HTTP/2 і передає компактні бінарні повідомлення Protobuf замість JSON. Перший запит кожного типу триває довше (з'єднання, прогрів кешів сервісів), тому в порівнянні не враховується.

![HTTP vs gRPC](docs/lab06-http-vs-grpc.png)

### 6.5. Скріни
![Trace агрегувального запиту з gRPC-spans](docs/lab06-grpc-trace.png)

![Перший запит товару: промах L1 і L2, SQL-запит, запис у Redis](docs/lab06-cache-miss-trace.png)

![Повторний запит товару без SQL-span](docs/lab06-cache-hit-trace.png)

![Метрика попадань у кеш](docs/lab06-cache-metrics.png)


## 7. Лаб. 07. Резильєнтність (Polly), бізнес-метрики та Health Checks

### 7.1. Resilience клієнтів Aggregator
Standard Resilience Handler підключено до всіх HttpClient платформи в `Platform.ServiceDefaults` (`ConfigureHttpClientDefaults`). Для клієнтів Aggregator стандартний обробник спершу прибирається (`RemoveAllResilienceHandlers`), а потім додається власний з параметрами конкретного сервісу (`Platform.Aggregator/Resilience/`), тому обробники не нашаровуються.

| Параметр | orders-api | catalog-api | reviews-api |
|---|---|---|---|
| Критичність | критичний | критичний | некритичний |
| Повтори (retry) | 3, від 0.5 с | 4, від 0.2 с | 1, 0.2 с |
| Затримка | експоненційна, jitter | експоненційна, jitter | експоненційна, jitter |
| Таймаут спроби | 3 с | 2 с | 2 с |
| Загальний таймаут | 16 с | 15 с | 5 с |
| Circuit breaker: FailureRatio | 0.3 | 0.3 | 0.7 |
| Circuit breaker: MinimumThroughput | 10 | 10 | 5 |
| Circuit breaker: SamplingDuration | 30 с | 30 с | 30 с |
| Circuit breaker: BreakDuration | 15 с | 15 с | 30 с |

Обґрунтування:
- **orders-api** — без замовлення картку не зібрати (Aggregator повертає 503), тому кілька повторів і чутливий circuit breaker (розмикається вже за 30 % збоїв), щоб не чекати на сервіс, що систематично відмовляє.
- **catalog-api** — без товарів картка неповна, тому найбільше повторів; повтори дешеві, бо читання ідемпотентне й кешоване (Лаб. 06), а короткий таймаут спроби (2 с) не дає одній повільній спробі з'їсти весь бюджет часу.
- **reviews-api** — відгуки необов'язкові: Aggregator і без них повертає часткову відповідь з попередженням (Лаб. 05), тому один повтор, загальний таймаут 5 с і толерантний circuit breaker (0.7), який після розмикання довше дає сервісу відновитися (30 с).
- MinimumThroughput зменшено зі стандартних 100 до 10 / 5, бо на навчальному стенді мало запитів і з типовим значенням ланцюг ніколи б не розімкнувся.
- Таймаути узгоджені: `ServiceResiliencePolicy.EnsureConsistent()` під час старту перевіряє, що загальний таймаут не менший за найгірший випадок (таймаут спроби × кількість спроб + затримки) і що SamplingDuration щонайменше вдвічі довший за таймаут спроби. Deadline кожного gRPC-виклику дорівнює загальному таймауту політики.
- HTTP-клієнти: `Retry.DisableForUnsafeHttpMethods()` — POST/PUT/DELETE не повторюються, щоб не створити зміни двічі.
- gRPC-клієнти: повтори за gRPC-статусами (`Unavailable`, `ResourceExhausted`) задає `ServiceConfig` / `RetryPolicy` каналу, бо HTTP-обробник не бачить gRPC-статусів (вони приходять у трейлерах з HTTP 200). Щоб повтори не множилися, для gRPC-клієнтів повтори HTTP-рівня вимкнено, а circuit breaker і таймаути лишаються.
- Переходи circuit breaker логуються: `OnOpened` — Error, `OnHalfOpened` — Warning, `OnClosed` — Information; кожен повтор — Warning.

Graceful degradation Redis: усі операції з кешем у `Caching/` (Лаб. 06) і в Aggregator виконуються в `try/catch`; збій Redis записується в лог (`Redis is unavailable, ... is read from the database`), а запит обслуговується з бази даних.

![Події Polly в метриках](docs/lab07-polly-events.png)

![Переходи circuit breaker у логах](docs/lab07-circuit-opened-log.png)

### 7.2. Бізнес-метрики
Класи метрик (`Orders.Api/Metrics/OrderMetrics.cs`, `Catalog.Api/Metrics/CatalogMetrics.cs`) створюють Meter через `IMeterFactory` і зареєстровані як Singleton; Meter-и `Orders.Api`, `Catalog.Api`, `Cosmetics.Cache` і `Polly` додано в ServiceDefaults.

| Meter | Інструмент | Тип | Теги |
|---|---|---|---|
| Orders.Api | `orders.created` | Counter | `order.status` |
| Orders.Api | `orders.confirmed`, `orders.deleted` | Counter | — |
| Orders.Api | `orders.status_changed` | Counter | `order.status` |
| Orders.Api | `orders.operation.duration` | Histogram, мс | `operation`, `status` (success / failure) |
| Orders.Api | `orders.awaiting_confirmation` | Gauge | — |
| Orders.Api | `orders.operations.active` | Gauge | — |
| Catalog.Api | `products.created` | Counter | `product.active` |
| Catalog.Api | `products.price_changed` | Counter | `price.direction` (up / down / same) |
| Catalog.Api | `products.stock_changed` | Counter | `stock.change` (added / removed) |
| Catalog.Api | `catalog.operation.duration` | Histogram, мс | `operation`, `status` |
| Catalog.Api | `catalog.products.low_stock` | Gauge | — |
| Catalog.Api | `catalog.operations.active` | Gauge | — |

Тривалість записується для всіх операцій, включно з невдалими. Значення тегів — лише з коротких фіксованих списків; ідентифікаторів користувачів, замовлень чи товарів у тегах немає, тож кардинальність низька. Gauge `orders.awaiting_confirmation` і `catalog.products.low_stock` оновлюють фонові сервіси раз на 15 / 30 с легким запитом до БД.

![orders.created](docs/lab07-business-metrics.png)

![orders.operation.duration](docs/lab07-operation-duration.png)

### 7.3. Health checks

| Сервіс | Перевірки | Статус збою |
|---|---|---|
| orders-api | `orders-db` (SQL Server, `SELECT 1`), `redis-cache` | Unhealthy / Degraded |
| catalog-api | `catalog-db` (SQL Server, `SELECT 1`), `redis-cache` | Unhealthy / Degraded |
| reviews-api | `reviews-db` (MongoDB, ping), `redis-cache` | Unhealthy / Degraded |
| aggregator | `orders-api`, `catalog-api`, `reviews-api` (gRPC Health Checking Protocol, дедлайн 2 с), `redis-cache` | Unhealthy, Unhealthy, Degraded / Degraded |

Endpoints кожного сервісу (доступні не лише в Development):

| Endpoint | Що перевіряє |
|---|---|
| `/health/live` | лише процес (тег `live`), без зовнішніх залежностей |
| `/health/ready` | залежності з тегом `ready`: бази, Redis, gRPC-сервіси; JSON з деталями кожної перевірки |
| `/health` | усі перевірки; його використовує AppHost (`WithHttpHealthCheck("/health")`) |

Redis має статус Degraded, бо кеш необов'язковий: сервіс працює далі, читаючи з бази. Для reviews-api в Aggregator статус збою також Degraded — без відгуків картка замовлення все одно збирається. Мікросервіси відповідають на стандартний gRPC Health Checking Protocol (`AddGrpcHealthChecks`, `MapGrpcHealthChecksService`).

Перевірки: при зупиненому Redis `/health/ready` повертає Degraded, а сервіс продовжує відповідати; при зупиненому SQL Server `/health/live` відповідає 200, а `/health/ready` — 503.

![/health/ready з Degraded](docs/lab07-health-ready-degraded.png)

![Стан ресурсів у Dashboard](docs/lab07-resources-health.png)


## 8. Лаб. 08. Подієва мікросервісна архітектура з RabbitMQ

### 8.1. Що реалізовано
Політика дублювання з Лаб. 01 («оновлюється, коли Каталог надсилає подію») реалізована через RabbitMQ:
- Каталог публікує `ProductPriceChangedEvent` і `ProductRenamedEvent` → orders-api оновлює локальний довідник `dbo.Products` (Name, Price), reviews-api — `productName` в усіх відгуках і обговореннях товару. Ціни й назви в оформлених замовленнях (`OrderItems`) не змінюються — це знімок на момент покупки.
- Замовлення після підтвердження публікують `OrderStockConfirmedEvent` → Каталог зменшує залишок товарів.

Спільна бібліотека `Platform.EventBus` (RabbitMQ.Client 7.x, підключення через `Aspire.RabbitMQ.Client` — `builder.AddRabbitMQClient("messaging")`) містить базовий тип подій, топологію, publisher, базовий consumer, повтори й трасування. Контракти подій кожен сервіс тримає у своїй папці `IntegrationEvents/Events`.

### 8.2. Топологія
RabbitMQ запускається в AppHost: `AddRabbitMQ("messaging").WithDataVolume(...).WithManagementPlugin()`. Топологія оголошується в коді під час старту кожного споживача (повторне оголошення безпечне):

| Exchange (topic, durable) | Черга (durable) | Binding | Споживач | DLX (direct) → DLQ |
|---|---|---|---|---|
| `catalog-events` | `orders.catalog-sync` | `product.*` | orders-api | `catalog-events.dlx` → `orders.catalog-sync.dlq` |
| `catalog-events` | `reviews.catalog-sync` | `product.*` | reviews-api | `catalog-events.dlx` → `reviews.catalog-sync.dlq` |
| `orders-events` | `catalog.orders-sync` | `order.stock_confirmed` | catalog-api | `orders-events.dlx` → `catalog.orders-sync.dlq` |

Кожна черга має аргументи `x-dead-letter-exchange` і `x-dead-letter-routing-key` = назва черги, тому відхилене повідомлення потрапляє лише у DLQ свого сервісу.

![Exchanges](docs/lab08-rabbitmq-exchanges.png)

![Черги](docs/lab08-rabbitmq-queues.png)

### 8.3. Події та публікація
- Базовий `abstract record IntegrationEvent`: `EventId`, `OccurredAt`, `CorrelationId`, `SchemaVersion`; події незмінні (`sealed record`), названі в минулому часі й самодостатні (споживачу не потрібно звертатися до Каталогу).
- `RabbitMqEventPublisher`: JSON (System.Text.Json, camelCase), `Persistent`, `ContentType = application/json`, `MessageId = EventId`, `Type` = тип події, заголовки `x-correlation-id`, `x-event-type`, `x-schema-version`, W3C `traceparent`; кожна публікація логується.
- Подія публікується лише після успішного збереження: `SaveChanges` / `Commit` → інвалідація кешу → `PublishAsync` (`ProductService.ChangePriceAsync`, `RenameAsync`, `OrderService.ConfirmAsync`). Якщо транзакція не вдалася, подія не публікується. Якщо зміна збережена, а брокер недоступний, це логується як Error; повну гарантію доставки дав би Transactional Outbox (не реалізовано).

### 8.4. Споживання, ідемпотентність, повтори
- `RabbitMqConsumer` — `BackgroundService`: власний канал, оголошення топології, `BasicQosAsync(prefetchCount: 10)`, `AsyncEventingBasicConsumer`, `BasicConsumeAsync(autoAck: false)`, зупинка за `stoppingToken`; кожне повідомлення обробляється в окремому DI-scope обробником свого типу.
- Успіх → `BasicAckAsync`. Некоректний JSON, невідомий тип, несумісна версія схеми або бізнес-помилка → `BasicNackAsync(requeue: false)` → одразу DLQ.
- Тимчасовий збій (наприклад, недоступна БД) → повідомлення публікується повторно в ту саму чергу зі збільшеним `x-retry-count` (пауза 1, 2, 4 с), оригінал підтверджується; після 3 повторів → DLQ.
- Ідемпотентність:
  - orders-api: таблиця `dbo.ProcessedEvents` (EventId — первинний ключ, скрипт `db/p1/003_integration_events.sql`); запис EventId і оновлення товару — в одній транзакції; дублікат (помилка 2627) пропускається;
  - catalog-api: таблиця `ProcessedEvents` (EF-міграція `AddProcessedEvents`); EventId і зменшення залишку зберігаються одним `SaveChanges`;
  - reviews-api: колекція `processed_events` (унікальний `_id` = EventId). MongoDB у контейнері Aspire працює без replica set, тому транзакцій немає: EventId записується першим, а якщо оновлення не вдалося, запис видаляється, щоб повтор зміг застосувати подію.
- Захист від подій, що прийшли пізніше (out-of-order): orders-api зберігає `CatalogNameSyncedAt` і `CatalogPriceSyncedAt`, reviews-api — колекцію `product_name_sync`; старіша подія не перезаписує новіші дані.

![Повідомлення в DLQ](docs/lab08-dlq-message.png)

### 8.5. Трасування й логування
- Publisher створює Activity типу Producer і записує W3C `traceparent` у заголовки повідомлення; consumer відновлює контекст і створює Activity типу Consumer з тегами `messaging.system`, `messaging.destination.name`, `messaging.message.id`, `messaging.event.type`. ActivitySource `Platform.Messaging` додано в ServiceDefaults.
- Логи обробки виконуються в log-scope з `EventId`, `EventType`, `CorrelationId`, `Queue`, `RetryCount`; помилки логуються з повним stack trace і бізнес-контекстом (ProductId, OrderId).

![Наскрізний trace HTTP → Publish → Consume → DB](docs/lab08-trace.png)

### 8.6. Перевірка
1. Змінити ціну товару: `PUT /api/products/1/price` у catalog-api → за кілька секунд нова ціна в `GET /api/products/1` orders-api; ціни в `GET /api/orders/1` не змінюються.
2. Перейменувати товар: `PUT /api/products/1/name` → нова назва в `GET /api/reviews?productId=1`.
3. Дублікат: опублікувати те саме повідомлення з тим самим EventId через Management UI → у логах `Duplicate ... skipped`.
4. Зупинити orders-api, змінити кілька цін, запустити знову → усі події з черги обробляються.
5. Надіслати в `orders.catalog-sync` повідомлення з некоректним JSON → воно потрапляє в `orders.catalog-sync.dlq`.

## 9. Лаб. 09. Автентифікація та авторизація: ASP.NET Identity + JWT, Duende IdentityServer, Keycloak + Pulumi

### 9.1. Схема
```
Postman / Swagger / curl
        │  Bearer JWT від одного з трьох видавців
        ▼
Platform.ApiGateway :5000 ── перевіряє JWT (схема MultiIssuer), /auth/** анонімно, решта — "default" policy,
        │                    YARP transform додає X-User-Id із sub
        ├─► auth-api (/auth/**, /users/**)          ── Частина 1: ASP.NET Identity + JWT, база CosmeticsIdentityDb
        ├─► orders-api / catalog-api / payments-api ── [RequirePermission] за матрицею 3.3.1–3.3.3
        ├─► reviews-api                             ── [Authorize]
        └─► aggregator ── Client Credentials (IdentityServer, aggregator_service) ──► gRPC/HTTP до orders, catalog, reviews

Видавці токенів: auth-api (issuer cosmetics-auth) · Platform.IdentityServer https://localhost:5101 (окремий SQL Server 14334,
база CosmeticsIdentityServerDb) · Keycloak https://localhost:8080 (Aspire AddKeycloak, realm DevRealmDrivers створює Pulumi)
```

AppHost (`Platform.AppHost/AppHost.cs`, `PlatformAuthExtensions.cs`) передає сервісам `Jwt__*` (Auth Service), `IdentityServer__Authority` і посилання на ресурс `keycloak`. Параметри AppHost: `sql-password`, `jwt-secret` (≥ 32 символи), `keycloak-admin`, `keycloak-password`.

### 9.2. Частина 1. Auth Service (ASP.NET Identity + JWT)
Проєкт `Services/Auth/Auth.Api`, окрема база `CosmeticsIdentityDb` (міграція `InitialIdentity`), Gateway маршрутизує `/auth/**` і `/users/**`.

| Endpoint | Опис |
|---|---|
| `POST /auth/register` | реєстрація, роль `User`, лист підтвердження (mock — у логах `[MOCK EMAIL]`) |
| `POST /auth/login` | access token 15 хв + refresh token 7 днів (HttpOnly cookie; у Development також у тілі); lockout 5 спроб / 15 хв, вимагається підтверджений email |
| `POST /auth/refresh-token` | rotation: старий токен відкликається (`ReplacedByTokenHash`); повторне використання відкликаного → відкликаються всі токени користувача |
| `POST /auth/revoke-token`, `POST /auth/logout` | відкликання refresh token / вихід |
| `POST /auth/verify-email`, `POST /auth/resend-verification` | одноразовий токен підтвердження (повторно → 409) |
| `POST /auth/forgot-password`, `POST /auth/reset-password` | одноразовий токен скидання (2 год), після скидання всі refresh-токени відкликаються |
| `POST /auth/change-password`, `GET /auth/me` | для автентифікованого користувача |
| `/users`, `/users/{id}`, `/users/{id}/roles`, `/users/{id}/refresh-tokens` | `[Authorize]`; список, видалення й ролі — лише `Admin`, профіль — власник або `Admin` |

Refresh-токени зберігаються лише як SHA-256 хеш (таблиця `RefreshTokens`). Seed: `admin@cosmetics.local` (User + Admin), `olena@cosmetics.local` (User, customer 1).

### 9.3. Частина 2. Duende IdentityServer
Проєкт `Platform.IdentityServer` (Quickstart UI, ASP.NET Identity, EF Configuration/Operational stores, міграції `InitialPersistedGrant`, `InitialConfiguration`, `InitialApplication`), окремий SQL Server `identityserver-sql`.

| Clients | Grant | Scopes |
|---|---|---|
| `postman` | Authorization Code (redirect `https://oauth.pstmn.io/v1/callback`), offline access | openid, profile, email, orders.read/write, products.read/write, reviews.read, payments.read |
| `swagger` | Authorization Code + PKCE, public | openid, profile, orders.read/write, products.read/write |
| `aggregator_service` | Client Credentials | orders.read, products.read, reviews.read |

API resources (`aud`): `orders_api`, `products_api`, `reviews_api`, `payments_api`. Тестові користувачі: `alice` / `bob`, пароль `Pass123$`. Сервіси перевіряють токен через `Authority` + `Audience`; gRPC-сервіси для Aggregator захищені scope-політиками (`[Authorize(Policy = "orders.read")]` тощо). Swagger UI orders-api і catalog-api має кнопку **Authorize** (PKCE, клієнт `swagger`).

Aggregator (`Platform.Aggregator/Security`) отримує токен Client Credentials, кешує його до закінчення терміну мінус 60 с і додає до всіх gRPC/HTTP-викликів через `ClientCredentialsTokenHandler`.

### 9.4. Частина 3. Keycloak + Pulumi
Keycloak розгортається траєкторією Б: `builder.AddKeycloak("keycloak", 8080, ...)` з data volume; сервіси підключають `AddKeycloakJwtBearer("keycloak", "DevRealmDrivers", ...)` (Aspire.Keycloak.Authentication). Aspire 13 віддає Keycloak лише по HTTPS: `https://localhost:8080`.

Pulumi C# (`infra/keycloak`, провайдер `Pulumi.Keycloak` 6.15.0) створює 85 ресурсів:
- realm `DevRealmDrivers`;
- resource servers `orders-api`, `products-api`, `payments-api` (Authorization увімкнено, `ENFORCING`, `AFFIRMATIVE`): authorization scopes, resource, client roles з тими самими назвами, role policy на кожну роль, scope permission на кожен дозвіл;
- realm roles `admin`, `manager`, `user`, `guest` — composite з клієнтських ролей за матрицею (`PermissionMatrix.cs`);
- client scopes `orders_mgmt`, `products_mgmt`, `payments_mgmt` з audience mapper і mapper claim `permissions`;
- clients через factory pattern (`KeycloakClientFactory`): `postman` (Authorization Code + password grant для тестів), `swagger` (public, PKCE S256), `aggregator-service` (Client Credentials, service account з `orders:read`, `products:read`), а також resource servers; default scopes, audience mapper і mapper `permissions` — extension methods у `KeycloakClientExtensions` (`WithDefaultScopes`, `WithAudienceMapper`, `WithPermissionsMapper`);
- users `alice` (admin), `bob` (manager), `carol` (user), `dave` (guest) — тимчасовий пароль, підтверджений email.

```
cd infra\keycloak
set PULUMI_CONFIG_PASSPHRASE=lab09
pulumi login --local
pulumi stack init dev
pulumi config set keycloakUrl https://localhost:8080
pulumi config set --secret keycloakPassword <пароль адміністратора Keycloak>
pulumi config set --secret postmanSecret postman-kc-secret
pulumi config set --secret aggregatorSecret aggregator-kc-secret
pulumi config set --secret userInitialPassword Temp#2026Pass
pulumi preview
pulumi up --yes
pulumi stack output        # RealmUrl, AdminConsoleUrl, ClientIds, ClientSecrets
pulumi destroy --yes       # очищення після демонстрації
```

![pulumi up](docs/lab09-pulumi-up.png)

Матриця доступу:

| Сервіс | Endpoint | Permission | admin | manager | user | guest |
|---|---|---|---|---|---|---|
| Orders | `GET /api/orders`, `GET /api/orders/{id}` | `orders:read` | ✓ | ✓ | ✓ | |
| Orders | `POST /api/orders` | `orders:create` | ✓ | ✓ | ✓ | |
| Orders | `PUT /api/orders/{id}`, `POST /api/orders/{id}/status` | `orders:update` | ✓ | ✓ | | |
| Orders | `DELETE /api/orders/{id}` | `orders:delete` | ✓ | | | |
| Orders | `POST /api/orders/{id}/approve` (`/confirm`) | `orders:approve` | ✓ | ✓ | | |
| Products | `GET /api/products`, `GET /api/products/{id}`, `GET /api/categories/**` | `products:read` | ✓ | ✓ | ✓ | ✓ |
| Products | `POST /api/products` | `products:create` | ✓ | ✓ | | |
| Products | `PUT /api/products/{id}/price`, `/name`, `POST /stock/add`, `/stock/remove` | `products:update` | ✓ | ✓ | | |
| Products | `DELETE /api/products/{id}` | `products:delete` | ✓ | | | |
| Products | `POST /api/products/{id}/publish` | `products:publish` | ✓ | ✓ | | |
| Payments | `GET /api/payments`, `GET /api/payments/{id}` | `payments:read` | ✓ | | | |
| Payments | `POST /api/payments/process` | `payments:process` | ✓ | | | |
| Payments | `POST /api/payments/refund` | `payments:refund` | ✓ | | | |

### 9.5. Авторизація в мікросервісах
- `Platform.ServiceDefaults/Security/PlatformAuthentication.cs`: policy scheme `MultiIssuer` читає `iss` токена і передає його схемі `AuthService` (HMAC-SHA256), `IdentityServer` (Authority) або `Keycloak`; `MapInboundClaims = false`, ролі `realm_access.roles` переносяться в claim `role`.
- У `Orders.Api`, `Catalog.Api`, `Payments.Api` папка `Authorization/`: `Permissions`, `PermissionRequirement`, `PermissionAuthorizationHandler`, `RequirePermissionAttribute`, `PermissionGrants`. Політика на кожен дозвіл реєструється в `Program.cs`, `[RequirePermission(...)]` стоїть на кожному endpoint.
- `PermissionGrants` збирає дозволи залежно від видавця: Keycloak — `authorization.permissions[].scopes` (RPT), claim `permissions` і `resource_access.{client}.roles`; IdentityServer — scopes (`orders.read` → `orders:read`, `orders.write` → create/update/delete/approve ...); Auth Service — ролі (`Admin` — усе, `User` — `orders:read`, `orders:create`, `products:read`). Відмова логується з переліком наявних дозволів.
- Claims у бізнес-логіці: користувач Auth Service з claim `customer_id` бачить і створює лише замовлення свого клієнта (`CustomerAccess`).
- Gateway (варіант А): валідує токени, `AuthorizationPolicy` у маршрутах YARP, transform `X-User-Id`, логування 401/403; `Platform.ApiGateway/Dockerfile` (збірка з кореня: `docker build -f Platform.ApiGateway/Dockerfile .`).
- `Payments.Api` — заглушка (in-memory) з трьома операціями.

### 9.6. Перевірка
1. Запустити `Platform.AppHost`, виконати `pulumi up` (п. 9.4).
2. Увійти в https://localhost:8080/realms/DevRealmDrivers/account під `alice`, `bob`, `carol`, `dave` з паролем `Temp#2026Pass` і задати нові (`Alice#2026Pass`, `Bob#2026Pass`, `Carol#2026Pass`, `Dave#2026Pass`).
3. Запустити скрипт: `powershell -ExecutionPolicy Bypass -File docs\lab09\check-lab09.ps1`. Він проганяє кожен endpoint з матриці для 4 ролей, перевіряє RPT менеджера і зберігає:
   - [docs/lab09/matrix-results.md](docs/lab09/matrix-results.md) — таблиця фактичних кодів;
   - `docs/lab09/jwt-auth-service-admin.json` (roles), `jwt-identityserver-client-credentials.json` (без `sub`), `jwt-keycloak-manager.json` (`permissions`), `jwt-keycloak-manager-rpt.json` (`authorization.permissions`).
4. Postman: [docs/lab09/Lab09.postman_collection.json](docs/lab09/Lab09.postman_collection.json) — register/login/refresh/revoke/logout, reset password, Authorization Code (IdentityServer і Keycloak), Client Credentials, RPT, папка матриці з тестами на очікуваний код (Collection Runner).

![Перевірка матриці](docs/lab09-matrix-check.png)

![Тимчасовий пароль Keycloak](docs/lab09-keycloak-temp-password.png)

![Ресурси в Dashboard](docs/lab09-aspire-resources.png)

## 10. Лаб. 10. Розгортання в Kubernetes: Aspir8 (aspirate) і ручні маніфести

Кластер — Kubernetes у Docker Desktop (`kubectl config use-context docker-desktop`). Перед розгортанням зупиніть `Platform.AppHost` (порти 8080, 14333 та ресурси Docker).

### 10.1. Частина 1. Aspir8 (aspirate)
Aspirate (`prom3theu5/aspirational-manifests`, v9.1.0) читає manifest AppHost (`dotnet run --publisher manifest`), збирає образи проєктів (`dotnet publish /t:PublishContainer`) і генерує Kustomize-маніфести в `Platform.AppHost/aspirate-output`.

```
dotnet tool install -g aspirate
set DOTNET_ROLL_FORWARD=Major        # aspirate зібраний під .NET 9, на машині лише .NET 10
cd Platform.AppHost
aspirate init                        # один раз: реєстр не задаємо — образи лишаються в локальному Docker
aspirate generate                    # образи + маніфести в ./aspirate-output
aspirate apply                       # або: kubectl apply -k ./aspirate-output
kubectl get pods,services
kubectl port-forward service/gateway 8080:8080
aspirate destroy                     # перед частиною 2
```

Що змінено в коді, щоб платформа працювала в кластері без Aspire:
- `Orders.Api/Database/OrdersDatabaseInitializer.cs` — у Kubernetes немає `WithCreationScript`, тому orders-api сам створює `CosmeticsOrdersDb` зі скриптів `db/p1` (вбудовані ресурси), якщо бази ще немає (`Database__InitializeOnStartup=true` в AppHost);
- catalog-api: seed керується `Seeding__Enabled` (у Production за замовчуванням вимкнений), повторні спроби міграції, поки SQL Server стартує;
- health endpoints Лаб. 07 (`/health/live`, `/health/ready`) у `Platform.ServiceDefaults` зареєстровані в усіх середовищах, а не лише в Development.

Aspirate шифрує лише рядки підключення і `MSSQL_SA_PASSWORD`; паролі Redis, RabbitMQ, MongoDB, Keycloak і ключ JWT він записує в `kustomization.yaml` відкритим текстом. Тому перед комітом виконується `Platform.AppHost/redact-aspirate-secrets.ps1` (значення → `<redacted>`), а `aspirate-state.json` і файли `.*.secrets` додано в `.gitignore`.

![aspirate apply](docs/lab10-aspirate-pods.png)

### 10.2. Частина 2. Ручне розгортання (`deploy/k8s`)
- Багатоетапні Dockerfile: `Services/Catalog/Catalog.Api/Dockerfile`, `Platform.ApiGateway/Dockerfile` — збірка в `mcr.microsoft.com/dotnet/sdk:10.0` (спершу `.csproj` і `dotnet restore` окремим шаром), фінальний образ `mcr.microsoft.com/dotnet/aspnet:10.0` на порту 8080; `.dockerignore` не пускає в контекст `bin/obj`.
- Deployment (2 репліки, `imagePullPolicy: IfNotPresent`, `containerPort: 8080`, `livenessProbe /health/live`, `readinessProbe /health/ready`) і ClusterIP Service (port 80 → targetPort 8080) для catalog-api і gateway; інфраструктура catalog-api — SQL Server, Redis, RabbitMQ.

```
docker build -t catalog-api:v1 -f Services/Catalog/Catalog.Api/Dockerfile .
docker build -t gateway:v1 -f Platform.ApiGateway/Dockerfile .
powershell -ExecutionPolicy Bypass -File deploy\k8s\create-secrets.ps1
kubectl apply -f deploy/k8s/
kubectl get pods,services
```

![Ручне розгортання](docs/lab10-manual-pods.png)

### 10.3. Частина 3. ConfigMap, Secret, DNS
- `deploy/k8s/configmap.yaml`: `gateway-config` — `services__catalog-api__http__0: "http://catalog-api"` та інші адреси у форматі service discovery Aspire (Лаб. 05), тому код Gateway не змінюється; `catalog-config` — Redis і seed.
- Secrets створюються лише `kubectl create secret` (`deploy/k8s/README.md`, `create-secrets.ps1`): `catalog-secrets` (`ConnectionStrings__CatalogDb`, `ConnectionStrings__messaging`, `Jwt__SecretKey`), `gateway-secrets` (`Jwt__SecretKey` з Лаб. 09), `sql-secrets`, `rabbitmq-secrets`; підключені через `envFrom: configMapRef / secretRef`.
- Gateway звертається до `http://catalog-api` — вбудований DNS Kubernetes перетворює ім'я на адресу Service.

```powershell
kubectl port-forward service/gateway 8080:80
$token = .\deploy\k8s\new-dev-token.ps1      # JWT, підписаний ключем із gateway-secrets
curl.exe -i http://localhost:8080/api/products -H "Authorization: Bearer $token"
```

![GET /api/products через port-forward](docs/lab10-products.png)

Контрольні точки (видалення пода, readiness без бази, `rollout restart` після зміни ConfigMap, Base64 у Secret) — у `deploy/k8s/README.md`.

### 10.4. Aspirate і ручні маніфести
| | Aspirate | Власні маніфести |
|---|---|---|
| Джерело | модель AppHost (manifest), усі ресурси платформи | лише потрібні сервіси (gateway, catalog-api + інфраструктура) |
| Образи | `dotnet publish /t:PublishContainer` без Dockerfile | багатоетапні Dockerfile |
| Формат | Kustomize: Deployment + Service + `configMapGenerator`/`secretGenerator` на кожен ресурс | окремі YAML-файли, `kubectl apply -f` |
| Репліки | 1, `strategy: Recreate` | 2, rolling update |
| Пробі | немає | startup/liveness `/health/live`, readiness `/health/ready` |
| Конфігурація | env з manifest; адреси `http://<ім'я>:8080` | ConfigMap з адресами `http://<ім'я>` (Service port 80) |
| Секрети | шифрує рядки підключення паролем aspirate; інші паролі — відкритим текстом | Secrets лише через `kubectl create secret`, у репозиторії немає значень |

