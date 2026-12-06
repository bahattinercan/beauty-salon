# 🏨 Beauty Salon Backend — Detaylı Dokümantasyon

> Kapsam: `apps/api/` (Node.js 22.23.4 — `.tool-versions` ile pinli / Express 5 / Sequelize 6 / **PostgreSQL 16**)
> Kaynak: `src/` kodundan, `tests/` suite'inden, **17 migration**'ın ürettiği Postgres şemasından (`beauty_salon`) ve canlı sunucu üzerinde yapılan gerçek isteklerden çıkarılmıştır.
> **Doğrulama tarihi: 2026-11-02** (`npm test` → **357 passing / 0 failing**, `TZ=UTC` ve `TZ=Europe/Istanbul`; `npm run migrate:status` → 17/17 `up`)
>
> 📁 Modüler asıl dokümantasyon: **`docs/api/`** (README + 01…12 + `openapi.yaml`). Bu dosya tek sayfalık özettir; ayrıntı ve güncel doğrulama `docs/api/` setindedir. Eski (bozuk) içerik `docs/BACKEND-API.md.bak` dosyasında yedeklendi.

---

## 1. Genel Bakış

Güzellik salonları için çok rollü (CUSTOMER / SALON_OWNER / ADMIN) REST API.

- Müşteri: salon arar, yakındaki salonları listeler, hizmet + çalışan seçip randevu alır, randevusunu iptal eder, tamamlanan randevuya yorum yapar, salonları favorilere ekler, bildirimlerini okur.
- Salon sahibi: salon/çalışan/hizmet/ürün yönetir, randevu durumunu değiştirir, yorumlara yanıt verir, e-posta/telefonunu OTP ile değiştirir.
- Admin: platform genelini denetler (dashboard, salonlar, randevular, yorumlar, kullanıcılar), salon onaylar, yorum görünürlüğünü değiştirir.

**Temel özellikler:** JWT (access + refresh, refresh hash'li saklanır), express-validator, Multer upload, rate limiting, Helmet, CORS, Nodemailer (Mailtrap), Twilio SMS (fallback: konsol), local dosya saklama.

---

## 2. Çalıştırma

```bash
cd apps/api
npm install

npm run dev        # nodemon (NODE_ENV=development → morgan logging + SQL logging açık)
npm start          # production
bash scripts/db-ready.sh # kapı: tünel/port + DB_DIALECT + .env + bekleyen migration (exit 0/1)
npm run migrate    # sequelize-cli db:migrate → Postgres (dev: beauty_salon)
npm run migrate:status   # 17 migration'ın uygulanma durumu
node tests/helpers/ensure-test-db.js  # test DB (beauty_salon_test) yoksa oluştur + migrate et
npm run seed       # manuel seed (idempotent)
npm test           # node --env-file=.env.test mocha "tests/**/*.test.js" (Postgres test DB zorunlu)
```

`.env` `PORT=3000` yazar; bu makinede 3000 başka bir projeye ait olduğu için API **3200** ile çalıştırılıyor:
`PORT=3200 NODE_ENV=development node src/server.js`.

`src/server.js` açılış sırası:

1. `dotenv` yüklenir
2. `connectDB()` → `sequelize.authenticate()` (Postgres; dialect `DB_DIALECT`'ten, varsayılan `postgres`)
3. `User.count() == 0 || Salon.count() == 0` ise `seed()` çalışır (seed, migration sayısı eksikse `exit 1`)
4. `app.listen(PORT)`

> **DB-001 P1:** Açılışta `sequelize.sync()`, `dropBackupTables()` ve `ensureColumns()` **yoktur**. Şema tek doğruluk
> kaynağı olan migration'lardan oluşur; eksik şema sessizce onarılmaz, `seed`/`test` açık hata verir.

> **DB (Postgres):** `src/config/database.js` tek `buildSequelizeOptions(env)` factory'si üretir; hem runtime hem
> `sequelize-cli` aynı factory'yi kullanır. Dev DB `beauty_salon`, test DB `beauty_salon_test` (`.env.test`,
> `DB_DIALECT=postgres`); erişim `DB_HOST=localhost` + `DB_PORT=5433` (docker + SSH tüneli) üzerinden.
> Tünel/DB yoksa `scripts/db-ready.sh` **açık hata + exit 1** verir, kapı sessiz geçmez.

---

## 3. Ortam Değişkenleri (`.env` / `.env.test`)

| Değişken | Default | Kullanım yeri |
|---|---|---|
| `PORT` | 3000 | `server.js` |
| `NODE_ENV` | development | `app.js` (morgan), `database.js` (logging, db dosyası) |
| `API_PREFIX` | `/api/v1` | `app.js` route mount |
| `JWT_SECRET` | — | access token + `authenticate` |
| `JWT_REFRESH_SECRET` | — | refresh token |
| `JWT_EXPIRATION` | `15m` | access token ömrü |
| `JWT_REFRESH_EXPIRATION` | `7d` | refresh token ömrü |
| `RATE_LIMIT_WINDOW` | 60000 ms | genel limiter |
| `RATE_LIMIT_MAX` | 100 | genel limiter |
| `MAX_FILE_SIZE` | 5242880 (5MB) | Multer `limits.fileSize` |
| `UPLOAD_DEST` | `./uploads` | Multer hedefi — **artık kullanılıyor** (cwd'e göre çözülür) |
| `ALLOWED_ORIGINS` | `http://localhost:3000,3001,8080` | `app.js` CORS; development'ta localhost/127.0.0.1 herhangi port da kabul edilir |
| `SMTP_HOST/PORT/USER/PASS/FROM` | Mailtrap sandbox | `utils/mailer.js` |
| `DB_DIALECT` | `postgres` | dialect seçimi (`postgres` \| `sqlite`); `sqlite` yalnız geri dönüş yolu |
| `DB_HOST/PORT/NAME/NAME_TEST/USER/PASSWORD` | postgres | **runtime + `sequelize-cli`** (aynı connection factory); test DB adı `beauty_salon_test` |
| `DB_STORAGE` | yok | yalnız `DB_DIALECT=sqlite` iken dosya yolu |
| `TWILIO_ACCOUNT_SID/AUTH_TOKEN/PHONE_NUMBER` | yok | `utils/sms.js` (yoksa konsola OTP yazar) |

---

## 4. Klasör Yapısı

```
apps/api/
├── src/
│   ├── server.js                 # entry point (db authenticate + seed + listen)
│   ├── app.js                    # Express app: güvenlik, parser, static, routes, error handler
│   ├── config/
│   │   ├── database.js           # tek connection factory (DB_DIALECT) + NUMERIC parser
│   │   └── sequelize-config.js   # sequelize-cli config (aynı factory)
│   ├── models/                   # 12 model + index.js (ilişkiler)
│   ├── controllers/              # 14 controller
│   ├── routes/                   # 14 route dosyası + index.js
│   ├── middlewares/              # auth, errorHandler, upload, validate
│   ├── validators/               # auth, salon, appointment, review, product, uuid
│   ├── utils/                    # helpers, mailer, sms
│   ├── seeders/                  # seed.js, reset.js
│   └── database/migrations/      # 17 migration (Postgres)
├── tests/                        # 14 dosya, 357 test + helpers/
├── uploads/                      # yüklenen dosyalar
├── scripts/db-ready.sh           # kapı: tünel/port + DB_DIALECT + .env + migrate:status
└── .sequelizerc
```

---

## 5. İstek Yaşam Döngüsü (middleware sırası)

```
1. helmet()                 → güvenlik headerları
2. cors()                   → ALLOWED_ORIGINS + development'ta localhost/127.0.0.1 herhangi port
                             Origin göndermeyen istekler (curl/Postman/supertest) kabul edilir
                             credentials:true · methods: GET, POST, PUT, PATCH, DELETE
                             headers: Content-Type, Authorization
3. limiter                  → genel: RATE_LIMIT_WINDOW / RATE_LIMIT_MAX (standardHeaders:true)
4. authLimiter              → /auth/login, /auth/register: 10 istek / 60 sn (hardcoded)
5. refreshLimiter           → /auth/refresh: 60 istek / 60 sn (hardcoded)
                             (3-5 test ortamında devre dışı)
6. express.json (10mb), express.urlencoded (10mb), cookieParser()
7. morgan('dev')            → yalnızca NODE_ENV=development
8. /uploads static          → apps/api/uploads
9. API_PREFIX (varsayılan /api/v1) → routes
10. 404 handler             → { success:false, message:"Route bulunamadı: METHOD url" }
11. errorHandler            → global (bkz. §7)
```

Route mount listesi (`src/routes/index.js`): `auth, users, salons, staff, services, categories, appointments, reviews, favorites, upload, admin, notifications, products, settings` + `GET /` (endpoint dizisi) + `GET /health`.

---

## 6. Yanıt Formatı

### Başarılı (`utils/helpers.js → successResponse`)

```json
{
  "success": true,
  "data": { ... },
  "timestamp": "2026-10-12T16:49:34.832Z"
}
```

### Sayfalılı (`paginatedResponse`)

```json
{
  "success": true,
  "data": {
    "data": [ ... ],
    "meta": { "total": 42, "page": 1, "limit": 20, "totalPages": 3 }
  },
  "timestamp": "..."
}
```

`paginate(page=1, limit=20)` → `limit` en fazla **100**, en az 1.

> Not: `successResponse(res, paginatedResponse(...))` nedeniyle sayfalı endpoint'lerde `data.data` şeklinde iç içe bir alan vardır. `GET /notifications` bunun istisnasıdır: `data` doğrudan `{ data, meta }` döner.

### Hatalı

```json
{ "success": false, "message": "...", "errors": ["..."] }
```

### Gerçek örnek (canlı)

```
GET /api/v1/health
{"success":true,"message":"Beauty Salon API is running","timestamp":"2026-10-12T16:49:34.832Z"}

GET /api/v1/nope
{"success":false,"message":"Route bulunamadı: GET /api/v1/nope"}
```

> ⚠️ `underscored: true` + `field:` eşlemesi nedeniyle `toJSON()` bazı alanları **iki kez** basar: `ownerId` ve `owner_id`. İstemci tarafında buna dikkat edilmeli.

---

## 7. Hata İşleme (`middlewares/errorHandler.js`)

| Hata | HTTP | Mesaj |
|---|---|---|
| `SequelizeValidationError` | 400 | `Doğrulama hatası` + `errors[]` |
| `SequelizeUniqueConstraintError` | 409 | `Bu <alan> zaten kullanılıyor` |
| `SequelizeForeignKeyConstraintError` | 400 | `İlişkili kayıt bulunamadı` |
| `err.type === 'validation'` | — | **Kaldırıldı (2026-11-02, commit `51076e9`):** dal ölüydü — hiçbir yerde bu tipte hata üretilmiyordu |
| Multer `LIMIT_FILE_SIZE` | 400 | `Dosya boyutu çok büyük (max 5MB)` |
| `TokenExpiredError` | 401 | `Oturum süresi dolmuş...` (auth middleware'inde) |
| `JsonWebTokenError` | 401 | `Geçersiz token` (auth middleware'inde) |
| `err.statusCode` | o kod | `err.message` |
| Genel | 500 | `Sunucu hatası` (development'ta `stack` eklenir) |

> **`err.type === 'validation'` dalı 2026-11-02'de silindi** (commit `51076e9`): `validate` middleware'i doğrulama hatalarını kendi yanıtlar ve `next(error)` çağırmaz, dolayısıyla dal hiç çalışmıyordu. Doğrulama: `grep -rn "err.type" apps/api/src` → **0 eşleşme**.
> Multer `fileFilter` reddi `error.statusCode = 400` ile düşer → **400** (canlı doğrulandı).

---

## 8. Kimlik Doğrulama ve Yetkilendirme

### Token üretimi (`controllers/auth.controller.js`)

```js
payload = { sub: user.id, email: user.email, role: user.role }
accessToken  → JWT_SECRET,  expiresIn JWT_EXPIRATION (15m)
refreshToken → JWT_REFRESH_SECRET, expiresIn JWT_REFRESH_EXPIRATION (7d)
```

Refresh token DB'de **bcrypt (12 tur) hash'li** saklanır (`users.refresh_token`). Her `refresh`'te rotate edilir; `logout`'a temizlenir.

### Middleware'ler (`middlewares/auth.js`)

- `authenticate` — `Authorization: Bearer <token>` zorunlu. User `findByPk(decoded.sub)` ile çekilir, `isActive` kontrolü yapılır, `req.user` set edilir. 401 / 500.
- `authorize(...roles)` — `req.user.role` rol listesinde değilse 403.

> **`optionalAuth` kaldırıldı (2026-11-02, commit `51076e9`).** Eskiden token varsa doğrular, yoksa/bozuksa sessizce devam ederdi; `salon.routes.js`'te import edilmesine rağmen hiçbir route'ta kullanılmıyordu → tanım + export + import silindi. Güncel tek kaynak: `apps/api/src/middlewares/auth.js:72` → `module.exports = { authenticate, authorize }`. Doğrulama: `grep -rn "optionalAuth" apps/api/src` → **0 eşleşme**.

### Roller

`CUSTOMER` (default), `SALON_OWNER`, `ADMIN`. Kayıtta yalnızca `CUSTOMER` veya `SALON_OWNER` verilebilir; `ADMIN` seed ile oluşur.

### Sahiplik kontrolü

Rol kontrolü dışında controller'larda nesne bazlı kontrol vardır:
- Salon: `salon.ownerId === req.user.id`
- Staff / Service / Product / Review reply: salonun `ownerId` üzerinden
- Appointment status: `appointment.salon.ownerId`
- Appointment cancel / Review create: `customerId === req.user.id`

> **`GET /appointments/salon/:salonId` sahiplik kontrolü içerir (kapatıldı, `#1`):** salon yoksa **404**, `SALON_OWNER` başka salonun randevularını isterse **403** (`apps/api/src/controllers/appointment.controller.js:252-260`); route'ta `authenticate` + `authorize('SALON_OWNER','ADMIN')` var (`apps/api/src/routes/appointment.routes.js:15`).
> **`GET /admin/*` uçlarının tamamı ADMIN'e kapalıdır:** `router.use(authenticate, authorize('ADMIN'))` (`apps/api/src/routes/admin.routes.js:13`) → `SALON_OWNER` bu uçlara hiç erişemez (403).
> **`GET /reviews/salon/:salonId` public ve sahiplik kontrolü içermez** — kayıt `#2` açık (`apps/api/src/routes/review.routes.js:9`).

---

## 9. Veri Modeli

### ER özeti

```
User 1──N Salon (owner_id)
Salon 1──N Staff
Salon 1──N Service
ServiceCategory 1──N Service
Staff N──M Service (StaffService)
User 1──N Appointment (customer_id)
Salon 1──N Appointment
Staff 1──N Appointment
Service 1──N Appointment
User 1──N Review (customer_id)
Salon 1──N Review
Appointment 1──1 Review (appointment_id unique)
User N──M Salon (Favorite)
Salon 1──N Product
User 1──N Notification
```

### users

| Kolon | Tip | Not |
|---|---|---|
| id | UUID (UUIDV4) | PK |
| email | STRING | **unique**, `isEmail` validate |
| phone | STRING | unique, nullable, E.164 (validator) |
| full_name | STRING | 2–100 validate |
| avatar_url | STRING | nullable |
| password_hash | STRING | `beforeCreate` hook → bcrypt(12) |
| role | ENUM | CUSTOMER / SALON_OWNER / ADMIN |
| is_verified | BOOLEAN | default false |
| is_active | BOOLEAN | default true |
| refresh_token | TEXT | bcrypt hash'li refresh |
| password_reset_token | STRING | OTP hash **veya** `EMAILCHANGE:<hash>:<base64 email>` |
| password_reset_token_expiry | DATE | 10 dk |
| created_at / updated_at | DATE | |

Instance metotları: `comparePassword(p)`, `toSafeJSON()` (passwordHash + refreshToken çıkarır).

### salons

| Kolon | Tip | Not |
|---|---|---|
| id | UUID | PK |
| owner_id | UUID | FK users |
| name | STRING | 2–100 |
| description | TEXT | |
| phone | STRING | |
| email | STRING | `isEmail` |
| logo_url / cover_image_url | STRING | |
| gallery_images | TEXT | JSON string; getter `JSON.parse`, setter `JSON.stringify` (P2 kararı: migration model ile hizalandı, TEXT) |
| address | STRING | min 5 (validator) |
| latitude / longitude | FLOAT | -90..90 / -180..180 |
| city / district | STRING | |
| rating_avg | FLOAT | default 0, 1 ondalık yuvarlanır |
| review_count | INTEGER | default 0 |
| is_active | BOOLEAN | soft delete alanı |
| is_verified | BOOLEAN | admin onayı |
| price_range | INTEGER | 1–3, default 2 |
| working_hours | TEXT | JSON get/set — `{ monday: { open:"09:00", close:"21:00" }, ... }` |
| pending_email / pending_phone | STRING | OTP akışı |
| email_change_token / _expiry | STRING / DATE | bcrypt hash + 10 dk |
| phone_change_token / _expiry | STRING / DATE | |

**Indexler:** `(latitude, longitude)`, `(city, district)`, `(is_active, is_verified)`.

> `working_hours` getter'ı çift-parse toleranslıdır: değer string gelirse `JSON.parse` eder, sonuç hâlâ string ise bir kez daha parse eder. Bu yüzden `JSON.stringify(...)` ile set edilen değerler de çalışır (eski sürümde string set edilirse getter string döner, slot/çalışma saati kontrolleri kırılırdı).

### staff

`id`, `salon_id`, `full_name`, `avatar_url`, `title`, `bio`, `is_active`, timestamps.

### service_categories

`id`, `name` (unique), `icon_name`, `sort_order` (default 0), `description` VARCHAR(255), `is_active` default true, `created_at` (**updated_at yok**).

### services

`id`, `salon_id`, `category_id`, `name`, `description`, `price` DECIMAL(10,2), `duration_minutes` INT, `image_url`, `is_active`, timestamps.

### staff_services (join)

`staff_id` (modelde `primaryKey: true`) + `service_id` (`ON DELETE CASCADE ON UPDATE CASCADE`), **timestamps yok**.

> Sequelize `primaryKey: ['staff_id','service_id']` composite PK desteklemez; fiili şemada PK yoktur → duplicate join kaydı engellenmez.

### appointments

| Kolon | Tip | Not |
|---|---|---|
| id | UUID | PK |
| customer_id / salon_id / staff_id / service_id | UUID | NOT NULL |
| date | DATEONLY | |
| start_time / end_time | TIME | `HH:MM` |
| status | ENUM | PENDING / CONFIRMED / CANCELLED / COMPLETED / NO_SHOW (default PENDING) |
| note | TEXT | max 500 (validator) |
| cancellation_reason | TEXT | |

**Indexler:** `(salon_id, date, status)`, `(staff_id, date)`, `(customer_id, status)`.

### reviews

`id`, `customer_id`, `salon_id`, `appointment_id` (**unique** → randevu başına 1 yorum), `rating` INT 1–5, `comment` TEXT, `images` JSONB default `[]`, `salon_reply` TEXT, `salon_reply_at` DATE, `is_visible` BOOLEAN default true, timestamps.

### favorites

`id` (PK) + `user_id` + `salon_id`, `created_at` (**updated_at yok**).

**Index:** `UNIQUE (user_id, salon_id)` — bir kullanıcı bir salonu yalnız bir kez favoriler.

### products

`id`, `salon_id`, `name`, `description`, `price` DECIMAL(10,2), `stock_quantity` INT default 0, `images` JSONB default `[]`, `category` STRING, `is_active`, timestamps.

### notifications

`id`, `user_id`, `title`, `body`, `type` ENUM(APPOINTMENT/REVIEW/ORDER/SYSTEM), `data` JSONB, `is_read` default false, `created_at` (**updated_at yok**).

> **Bildirim üreten hiçbir kod yoktur.** Sadece okuma/silme endpoint'leri vardır; bildirimler testte elle oluşturuluyor. Randevu/yorum/sipariş akışlarında `Notification.create` çağrısı yok.

### settings

`key` VARCHAR(255) PK (unique), `value` JSON NOT NULL, `created_at` (**updated_at yok**). Admin panel ayarları key/value olarak saklanır; DB'de olmayan anahtarlar `settings.controller.js` → `DEFAULTS` ile doldurulur.

---

## 10. Endpoint Referansı

Base: `http://localhost:3000/api/v1`

### 10.1 Genel

| Method | Path | Auth | Açıklama |
|---|---|---|---|
| GET | `/` | public | Endpoint dizisi |
| GET | `/health` | public | Sağlık kontrolü |

### 10.2 Auth

| Method | Path | Auth | Açıklama |
|---|---|---|---|
| POST | `/auth/register` | public (10/60sn) | Kayıt → user + accessToken + refreshToken |
| POST | `/auth/login` | public (10/60sn) | Giriş → user + tokenlar |
| POST | `/auth/refresh` | public (60/60sn) | Refresh token ile yeni çift |
| POST | `/auth/logout` | required | `refresh_token = null` |
| POST | `/auth/change-password` | required | currentPassword + newPassword (min 8, `changePasswordValidator` → 400 alan mesajı) → e-posta bildirimi |
| POST | `/auth/forgot-password` | public | 6 haneli OTP e-posta (10 dk) |
| POST | `/auth/reset-password` | public | email + token + newPassword (min 6) |

**Register body:** `email`, `password` (min 8, en az 1 büyük + 1 küçük + 1 rakam), `fullName` (2–100), `phone?` (E.164), `role?` (CUSTOMER/SALON_OWNER).
**Status:** 201, 400 (validator), 409 (email/phone mevcut), 429.

```json
{ "success": true,
  "data": { "user": { "id":"...","email":"doc@example.com","fullName":"Doc User","role":"CUSTOMER","isVerified":false,"isActive":true },
            "accessToken":"eyJ...","refreshToken":"eyJ..." },
  "timestamp":"..." }
```

**Login hataları:** 401 `Email veya şifre hatalı` (kullanıcı yok / şifre yanlış), 401 `Hesabınız devre dışı bırakılmış`.
**Forgot-password:** kullanıcı olmasa da aynı mesaj döner (enumeration koruması).

### 10.3 Users

| Method | Path | Auth | Açıklama |
|---|---|---|---|
| GET | `/users/me` | required | Profil (sınırlı alanlar) |
| PATCH | `/users/me` | required | `fullName`, `phone`, `avatarUrl` |
| GET | `/users` | ADMIN | Sayfalı liste, `createdAt DESC` |
| PATCH | `/users/:id/toggle-active` | ADMIN | `isActive` tersine çevir |
| POST | `/users/me/request-email-change` | required | `newEmail` → OTP (mevcut e-postaya gönderilir) |
| POST | `/users/me/confirm-email-change` | required | `token` → e-posta güncellenir |

> User modelinde `pending_email` / `email_change_token` alanı **yoktur**. `passwordResetToken` alanı `EMAILCHANGE:<hashedOtp>:<base64(newEmail)>` formatıyla yeniden kullanılır. Bu, şifre sıfırlama akışıyla **aynı alanı paylaşır** — bir akış diğerini bozabilir.

### 10.4 Salons

| Method | Path | Auth | Açıklama |
|---|---|---|---|
| GET | `/salons` | public | Sayfalı liste (yalnız `isActive && isVerified`) |
| GET | `/salons/nearby` | public | Haversine ile yakındaki salonlar |
| GET | `/salons/owner/my-salons` | SALON_OWNER | Kendi aktif salonları |
| GET | `/salons/:id` | public | Detay (owner + aktif staff + aktif services) |
| POST | `/salons` | SALON_OWNER | Oluşturma (validator) |
| PATCH | `/salons/:id` | SALON_OWNER (sahiplik) / ADMIN | Güncelleme |
| DELETE | `/salons/:id` | SALON_OWNER (sahiplik) / ADMIN | **Soft delete** (`isActive=false`) |
| PATCH | `/salons/:id/verify` | ADMIN | `isVerified=true` |
| POST | `/salons/:id/request-email-change` | SALON_OWNER (sahiplik) | OTP iste (`verifyVia`: `email`\|`sms`) |
| POST | `/salons/:id/confirm-email-change` | SALON_OWNER | OTP doğrula |
| POST | `/salons/:id/request-phone-change` | SALON_OWNER | OTP iste (`verifyVia`: `sms`\|`email`) |
| POST | `/salons/:id/confirm-phone-change` | SALON_OWNER | OTP doğrula |
| GET | `/salons/:salonId/staff` | public | Aktif çalışanlar (+hizmetleri) |
| POST | `/salons/:salonId/staff` | SALON_OWNER (sahiplik) \| ADMIN | Çalışan ekle (+`serviceIds`; `createStaffValidator` → 400 alan mesajı) |
| GET | `/salons/:salonId/services` | public | Aktif hizmetler (kategori `sortOrder` sırası) |
| POST | `/salons/:salonId/services` | SALON_OWNER (sahiplik) \| ADMIN | Hizmet ekle (`createServiceValidator` → 400 alan mesajı) |
| GET | `/salons/:salonId/products` | public | Aktif ürünler |
| POST | `/salons/:salonId/products` | SALON_OWNER (sahiplik) \| ADMIN | Ürün ekle (`createProductValidator` → 400 alan mesajı) |

**`GET /salons` query:** `page`, `limit` (max 100), `search` (name/address/city LIKE), `city`, `district`, `minRating` (≥), `priceRange` (1–3), `verified=true|false`, `categoryId` (INNER JOIN → o kategori hizmeti olan salonlar), `sortBy` = `rating` \| `newest` (default `createdAt DESC`).

> **`querySalonValidator` beyaz listesi (2026-11-02, commit `51076e9`):** `sortBy` yalnız `rating`/`newest`, `priceRange` int 1–3, `categoryId` UUID, `verified` yalnız `true`/`false`. Geçersiz değer **sessizce yok sayılmaz** → `validate` middleware'i **400** + alan adını içeren mesaj döner (ör. `sortBy yalnız "rating" veya "newest" olabilir`). Kaynak: `apps/api/src/validators/salon.validator.js:26-37`.

**`GET /salons/nearby`:** `latitude`, `longitude`, `radius` (0.1–100 km), `page`, `limit`. Önce derece bazlı bounding box (`radius/111.32`), sonra Haversine ile kesin mesafe, filtreleme ve mesafeye göre sıralama. Sonuç öğelerinde `distance` (km, 2 ondalık) alanı vardır.

**PATCH /salons/:id:** `email`, `pendingEmail`, `emailChangeToken`, `emailChangeTokenExpiry` body'den **silinir** (e-posta yalnızca OTP akışıyla değişir).

**OTP akışı:** 6 haneli OTP (`crypto.randomInt(100000,999999)`), bcrypt(10) hash'li, 10 dk geçerli. Doğrulamada süresi dolmuşsa token alanları temizlenir. Sahiplik kontrolü `ownerId === req.user.id` (ADMIN bu route'larda yetkili **değildir**).

### 10.5 Staff

| Method | Path | Auth | Açıklama |
|---|---|---|---|
| PATCH | `/staff/:id` | SALON_OWNER (sahiplik) \| ADMIN | Güncelle (`updateStaffValidator` → 400 alan mesajı); `serviceIds` verilirse join tablosu **önce silinip** yeniden yazılır |
| DELETE | `/staff/:id` | SALON_OWNER | Soft delete |

### 10.6 Services

| Method | Path | Auth | Açıklama |
|---|---|---|---|
| GET | `/services/:id` | public | Hizmet detayı (+kategori) |
| PATCH | `/services/:id` | SALON_OWNER (sahiplik) \| ADMIN | Güncelle (`updateServiceValidator` → 400 alan mesajı) |
| DELETE | `/services/:id` | SALON_OWNER | Soft delete |
| GET/POST | `/services/salons/:salonId/services` | public / SALON_OWNER (sahiplik) \| ADMIN | `service.routes`'taki ikinci mount (yayınlanan yol; aynı controller, `SALON_OWNER \| ADMIN` yetkisi ve gövde doğrulaması) |

### 10.7 Categories

| Method | Path | Auth | Açıklama |
|---|---|---|---|
| GET | `/categories` | public | `sortOrder ASC`; opsiyonel `?isActive=true\|false` filtresi |
| POST | `/categories` | ADMIN | `name`, `iconName` zorunlu, `sortOrder` default 0 → 409 duplicate |
| PATCH | `/categories/:id` | ADMIN | Kısmi güncelleme, çakışan ad → 409 |
| DELETE | `/categories/:id` | ADMIN | Transaction içinde pasifleştirme (`isActive: false`); yoksa 404, aynı yanıt biçimi, tekrarlar zararsız |

### 10.8 Appointments

| Method | Path | Auth | Açıklama |
|---|---|---|---|
| POST | `/appointments` | required | Randevu oluştur |
| GET | `/appointments/available-slots` | **public** (kodda `authenticate` yok) | 30 dk aralıklı slot listesi |
| GET | `/appointments/my` | required | Kendi randevuları (`status` filtresi) |
| GET | `/appointments/salon/:salonId` | SALON_OWNER / ADMIN | Salon randevuları (`date`, `status` filtresi) |
| PATCH | `/appointments/:id/status` | SALON_OWNER (sahiplik) / ADMIN | Durum geçişi |
| PATCH | `/appointments/:id/cancel` | required (sahiplik) | İptal (`reason` opsiyonel) |

**POST /appointments kuralları (sırayla):**
1. Gövde `serviceIds: [uuid]` (yeni, 1–5 hizmet) **veya** `serviceId` (tek, geriye dönük) taşır;
   aynı hizmet iki kez seçilemez → 400. Tüm hizmetler var ve `isActive` olmalı → 404
2. Tarih geçmiş olamaz → 400
3. `endTime` = `startTime + Σ service.durationMinutes`; `totalPrice` = `Σ price`,
   `totalDurationMinutes` = toplam süre. Hizmetler tek randevuda **sırayla** yapılır
4. Salon `isActive && isVerified` olmalı → 404; tüm hizmetler randevunun salonuna ait olmalı → 400
5. Salonun o günkü `workingHours` içinde olmalı (toplam süre kapanışa sığmalı) → 400 *(gün tanımı yoksa 400 — kapalı gün)*
6. `StaffService` üzerinden **seçilen hizmetlerin tamamını** sunan, **bu salona ait** aktif çalışanlar aday listesi olur (kesişim, `fullName ASC`):
   - `staffId` verilirse adaylar arasında olmalı → yoksa 400
   - `staffId` verilmezse ilk boş aday otomatik atanır; hiç boş yoksa 409
7. Aynı çalışan için `PENDING/CONFIRMED` çakışma → 409
8. `appointment_services` satırları yazılır (`price`/`duration_minutes`/`position` snapshot) → 201, `status = PENDING`

> Yanıt sözleşmesi: `services[]` (seçim sırasına göre), `totalPrice`, `totalDurationMinutes`
> ve geriye dönük uyumluluk için `service` (ilk hizmet) döner. Ortak serializer:
> `apps/api/src/utils/appointmentSerializer.js`. Şema: `appointment_services` tablosu
> (migration `20261112000019-create-appointment-services.js`), `appointments.total_price` /
> `total_duration_minutes`.
>
> `GET /appointments/available-slots` de `serviceIds=a,b` (virgüllü) kabul eder; slot uzunluğu
> toplam süredir ve personel havuzu kesişimdir. Testler: `apps/api/tests/appointment-multi-service.test.js`.

**Durum geçişleri:**
```
PENDING   → CONFIRMED | CANCELLED
CONFIRMED → COMPLETED | CANCELLED | NO_SHOW
COMPLETED / CANCELLED / NO_SHOW → terminal (işlem yapılamaz, 400)
```
`COMPLETED` yalnızca randevu saati geçmişse yapılabilir (`date + endTime`), aksi hâlde 400.

**`available-slots`:** salonun o günkü açık saatlerinde 30 dk aralıklarla slot üretir; `min + duration <= close` koşulunu sağlayan slotlar listelenir; `PENDING/CONFIRMED` randevularla çakışanlar `available:false` işaretlenir. Gün kapalıysa `[]` döner. Yanıt: `[{ "time": "09:00", "available": true }, ...]`.

> `staffId` opsiyoneldir ama doğrulanır; verilmezse `where: { staffId: undefined }` → Sequelize bu filtreyi yok sayar ve **tüm çalışanların** randevuları dikkate alınır.

### 10.9 Reviews

| Method | Path | Auth | Açıklama |
|---|---|---|---|
| POST | `/reviews` | required | Yorum oluştur |
| GET | `/reviews/salon/:salonId` | public | Sayfalı, yalnız `isVisible` |
| GET | `/reviews/my` | required | Kendi yorumları |
| PATCH | `/reviews/:id/reply` | SALON_OWNER (sahiplik) | `reply` (1–500) + `salonReplyAt` |
| PATCH | `/reviews/:id/toggle-visibility` | ADMIN | `isVisible` tersine çevir |

**POST kuralları:** randevu var olmalı (404), randevu **COMPLETED** olmalı (400), randevu yorumcuya ait olmalı (403), randevuya yorum yapılmamış olmalı (400). Yorum ve salon puanı **aynı transaction** içinde yazılır:

```
ratingAvg = round(AVG(visible ratings) * 10) / 10
reviewCount = COUNT(visible ratings)
```

### 10.10 Favorites

| Method | Path | Auth | Açıklama |
|---|---|---|---|
| GET | `/favorites` | required | Favori salonlar (`createdAt DESC`) |
| POST | `/favorites/:salonId` | required | **Toggle**: varsa sil → `{isFavorite:false}`, yoksa ekle → `{isFavorite:true}` (salon yoksa 404) |
| GET | `/favorites/:salonId/check` | required | `{ isFavorite: true|false }` |

### 10.11 Notifications

| Method | Path | Auth | Açıklama |
|---|---|---|---|
| GET | `/notifications` | required | Sayfalı; `isRead=true/false`, `type` filtresi, `createdAt DESC` |
| GET | `/notifications/unread-count` | required | `{ count }` |
| PATCH | `/notifications/:id/read` | required | Okundu işaretle |
| PATCH | `/notifications/read-all` | required | Tümünü okundu |
| DELETE | `/notifications/:id` | required | Sil |

Tüm route'lar `router.use(authenticate)` ile korunur; sorgular `user_id` ile sınırlıdır.

### 10.12 Products

| Method | Path | Auth | Açıklama |
|---|---|---|---|
| GET | `/salons/:salonId/products` | public | `search` (LIKE), `category`, `sortBy=price` (yoksa `createdAt DESC`) |
| GET | `/products/:id` | public | Detay |
| PATCH | `/products/:id` | SALON_OWNER (salon sahipliği) \| ADMIN | Güncelle (`updateProductValidator` → 400 alan mesajı) |
| DELETE | `/products/:id` | SALON_OWNER | Soft delete |

> `POST /salons/:salonId/products` `createProductValidator`, `PATCH /products/:id` `updateProductValidator` kullanır (ikisi de 400 alan mesajı döner). Kullanılmayan `queryProductValidator` kaldırılmış durumdadır.

### 10.13 Upload

| Method | Path | Auth | Açıklama |
|---|---|---|---|
| POST | `/upload/single` | required | form field `file` |
| POST | `/upload/multiple` | required | form field `files`, max 10 dosya |

- İzin verilen MIME: `image/jpeg`, `image/png`, `image/webp`, `image/gif`
- Max boyut: `MAX_FILE_SIZE` (5 MB)
- Dosya adı: `uuid + ext`, hedef `UPLOAD_DEST` (default `./uploads`, cwd'e göre)
- Yanıt: `{ url: "/uploads/<uuid>.png", originalName, size }`
- Statik erişim: `GET /uploads/<filename>`

### 10.14 Admin

| Method | Path | Auth | Açıklama |
|---|---|---|---|
| GET | `/admin/dashboard` | ADMIN | `stats`, `appointmentsByStatus`, `monthlyAppointments`, `recentReviews` |
| GET | `/admin/salons` | ADMIN | Sayfalı, `verified=true/false` filtresi, owner bilgisi |
| GET | `/admin/appointments` | ADMIN | Sayfalı, `status` filtresi, customer/salon/staff/service |
| GET | `/admin/reviews` | ADMIN | Sayfalı, customer/salon |

`dashboard` stats: `totalUsers`, `totalSalons` (aktif), `totalAppointments`, `pendingSalons` (aktif+onaysız), `recentAppointments` (son 7 gün), `newUsersThisWeek`, `totalRevenue` (COMPLETED randevuların hizmet fiyat toplamı, string), `completedAppointments`.

> ✅ Aylık seri dialect'e göre tek ifadeyle üretilir: Postgres → `date_trunc('month', date)`, `DB_DIALECT=sqlite` → `strftime('%Y-%m', date)`; her iki dalda kolon `sequelize.col` ile verilir.
> `totalRevenue` **string** döner (`toFixed(2)`); `monthlyAppointments` yalnız son 6 ayı ve **ay adını** verir (yıl bilgisi yoktur).

### 10.15 Settings

| Method | Path | Auth | Açıklama |
|---|---|---|---|
| GET | `/settings` | ADMIN | DB değerleri + `DEFAULTS` ile tamamlanır |
| PUT | `/settings` | ADMIN | `{ key: value, ... }` → her anahtar için `Setting.upsert` |

Bu ayarlar API davranışını **etkilemez** — yalnız depolanır ve admin panelde gösterilir.

---

## 11. Validatorlar

| Dosya | Kullanım |
|---|---|
| `auth.validator.js` | `registerValidator` (email, password min8 + büyük/küçük/rakam, fullName 2–100, phone E.164, role CUSTOMER/SALON_OWNER), `loginValidator`, `changePasswordValidator` (currentPassword zorunlu, newPassword min 8) |
| `salon.validator.js` | `createSalonValidator` (name 2–100, phone E.164, email?, address min5, lat -90..90, lng -180..180, city, district, description max1000, workingHours object), `querySalonValidator`, `nearbyValidator` (radius 0.1–100) |
| `staff.validator.js` | `createStaffValidator` (`POST /salons/:salonId/staff`), `updateStaffValidator` (`PATCH /staff/:id`) |
| `service.validator.js` | `createServiceValidator` (`POST /salons/:salonId/services` ve `POST /services/salons/:salonId/services`), `updateServiceValidator` (`PATCH /services/:id`) |
| `appointment.validator.js` | `createAppointmentValidator` (3 UUID, date `YYYY-MM-DD`, startTime `HH:MM`, note max500), `availableSlotsValidator` |
| `review.validator.js` | `createReviewValidator` (appointmentId UUID, rating 1–5, comment max1000, images array max4), `replyValidator` (1–500) |
| `product.validator.js` | `createProductValidator` (`POST /salons/:salonId/products`), `updateProductValidator` (`PATCH /products/:id`). `queryProductValidator` **kaldırıldı** (2026-11-02, commit `51076e9`) |

`validate` middleware'i `validationResult` boş değilse 400 + `errors[]` döner.

> `reset-password` minimumu **6**'dır; `change-password` ise `changePasswordValidator` ile `register` gibi **8**'dir.
> `product.validator.js`'te iki mesajda bozuk karakter var: `0 veya更大 olmalıdır`.

---

## 12. E-posta ve SMS

**`utils/mailer.js`** (Nodemailer, SMTP):
- `sendEmailChangeOtp(to, salonName, otp)`
- `sendPasswordChangedEmail(to, fullName)`
- `sendPasswordResetOtp(to, fullName, otp)`

**`utils/sms.js`** — `sendSmsOtp(toPhone, otp)`: `TWILIO_ACCOUNT_SID` + `TWILIO_AUTH_TOKEN` tanımlıysa Twilio ile gönderir, yoksa konsola `📱 [SMS DEV] Alıcı ... OTP ...` yazar.

> `mailer.js` test modunda veya SMTP yapılandırılmamışsa `[mailer:noop]` yazıp çıkar (gerçek SMTP'ye bağlanmaz).

> `twilio` `package.json`'de **yok**. Twilio env'i tanımlıysa `require('twilio')` throw eder → SMS akışı 500 ile patlar.

---

## 13. Seed (`src/seeders/seed.js`)

Test kullanıcıları (`src/seeders/seed.js` → `USERS`):

| E-posta | Şifre (dev default) | Rol |
|---|---|---|
| admin@beautysalon.com | `Admin123!` | ADMIN |
| salon@beautysalon.com | `Salon123!` | SALON_OWNER |
| salon2@beautysalon.com | `Salon123!` | SALON_OWNER |
| musteri@beautysalon.com | `Musteri123!` | CUSTOMER |

Şifreler repoda tutulmaz. Yerelde yukarıdaki dev default'ları kullanılır; üretimde
`SEED_ADMIN_PASSWORD`, `SEED_SALON_PASSWORD`, `SEED_CUSTOMER_PASSWORD`
zorunludur ve eksikse seed çalışmayı reddeder.

İçerik: 6 kategori (Saç, Tırnak, Cilt Bakımı, Makyaj, Epilasyon, SPA & Masaj), 12 salon (İstanbul ilçeleri, `isVerified:true`, `workingHours` dolu), 7 çalışan (salon 0: 3, salon 1: 2, salon 6: 1, salon 7: 1), 16 hizmet + StaffService bağları, 9 yorum (5'i salon yanıtlı) → her yorum için bir COMPLETED randevu, tüm salonların rating ortalamaları gerçek yorumlardan hesaplanır. Diğer 8 salonun çalışanı/hizmeti yoktur.

Seed **idempotenttir**: her kayıt `findOrCreate` ile eklenir, `category_id` NULL kalmış hizmetleri onarır. `npm run seed:reset` tüm tabloları FK sırasıyla temizler.

---

## 14. Migration'lar

`src/database/migrations/` içinde **17 migration** var (`20240101000001…13` + `20261102000014…17`). `.sequelizerc` → `src/config/sequelize-config.js`; bu dosya runtime ile **aynı** connection factory'yi (`buildSequelizeOptions`) kullanır.

Runtime da `src/config/database.js` ile **Postgres**'e gider (`DB_DIALECT=postgres`, varsayılan). Sonuçlar:
- Şema tek doğruluk kaynağıdır: migration'lar hem dev (`beauty_salon`) hem test (`beauty_salon_test`) şemasını üretir; `sequelize.sync()` kaldırıldı.
- `SequelizeMeta` 17/17 kayıt taşır; `npm run migrate:status` bekleyen migration'ı `down ...` satırıyla gösterir.
- P2'de eklenen migration'lar: `…14` `settings` tablosu, `…15` 11 eksik kolon, `…16` salon JSON kolonları → TEXT, `…17` `staff_services` timestamps drop. Şema drift'i `information_schema` karşılaştırmasıyla doğrulandı.
- `DB_DIALECT=sqlite` yalnız geri dönüş yoludur; o modda şema `.sqlite` dosyasında durur ve migration'lar uygulanmaz (bakımı durdurulmuş yol, bkz. DB-001 §6).

---

## 15. Testler

14 dosya, **357 test** — 2026-11-02'de Postgres üzerinde tamamı geçiyor (`TZ=UTC` + `TZ=Europe/Istanbul`):

> Aşağıdaki dosya bazı sayılar **2026-10-23 SQLite dönemi** sayımıdır (toplam 291); P4/P4b'de test verisi ve davranış düzeltmeleriyle toplam 357'ye çıktı. Güncel kabul: 357 passing / 0 failing.

| Dosya | Test |
|---|---|
| `salon.test.js` | 37 ✅ |
| `appointment.test.js` | 38 ✅ |
| `auth.test.js` | 27 ✅ |
| `service-staff.test.js` | 26 ✅ |
| `category.test.js` | 23 ✅ |
| `product.test.js` | 23 ✅ |
| `notification.test.js` | 22 ✅ |
| `review.test.js` | 22 ✅ |
| `user.test.js` | 23 ✅ |
| `favorite.test.js` | 13 ✅ |
| `upload.test.js` | 12 ✅ |
| `app.test.js` | 11 ✅ |
| `admin.test.js` | 8 ✅ |
| `settings.test.js` | 6 ✅ |

Altyapı notları:

1. **Paylaşılan connection:** `tests/setup.js` tek `sequelize` instance'ı kullanır; `teardownDB()` bilinçli olarak **no-op**'dur (dosya sonunda `close()` çağırmak sonraki dosyanın `before all` hook'unu kırardı). Bağlantı süreç çıkışında kapatılır.
2. **Test DB:** Postgres `beauty_salon_test` (`DB_DIALECT=postgres`); şema migration'lardan kurulur (`tests/helpers/migrator.js`), her test dosyası öncesi `TRUNCATE ... RESTART IDENTITY CASCADE`. `drop()`/`sync()` kullanılmaz; `DB_DIALECT=sqlite` ile test koşumu kasıtlı olarak engellenir.
3. **Rate limit:** `NODE_ENV=test` ise limiter'lar devre dışı (aksi halde supertest 429 alırdı).
4. **E-posta:** `NODE_ENV=test` veya SMTP yoksa `[mailer:noop]` — gerçek SMTP'ye bağlanmaz.
5. **Chai:** `expect(res).to.have.status(N)` kullanılmıyor, `to.have.property('status', N)` tercih ediliyor.
6. `npm test` Windows cmd'de `NODE_ENV=test mocha` biçimiyle kırılıyordu; script `node --env-file=.env.test ./node_modules/mocha/bin/mocha` olarak düzeltildi.

---

## 16. Bilinen Sorunlar / Teknik Borç (doğrulanmış)

| # | Sorun | Etki |
|---|---|---|
| 1 | `GET /appointments/available-slots`'te `authenticate` yok | CLAUDE.md "required" diyor; fiilen public |
| 2 | `GET /appointments/salon/:salonId` sahiplik kontrolü **eksikti** | **Çözüldü (kapatıldı, `#1`)** — 404/403 kontrolü eklendi (`apps/api/src/controllers/appointment.controller.js:252-260`) |
| 3 | Randevuda `serviceId` salon uyumu kontrol edilmiyor (staff uyumu kontrol ediliyor) | **Çözüldü (2026-11-02, commit `2b1677e`, `#7`)** — `service.salonId !== salon.id` → 400 (`apps/api/src/controllers/appointment.controller.js:41`), personel de aynı kontrolden geçiyor (`:45-46`) |
| 4 | `workingHours` gün tanımı yoksa çalışma saati kontrolü atlanıyor | **Çözüldü (2026-11-02, commit `2b1677e`, `#9`)** — tanımsız gün "kapalı gün" sayılıyor, kontrol atlanmıyor (`apps/api/src/controllers/appointment.controller.js:51-53`) |
| 5 | `workingHours` getter'ı çift-parse toleranslı | Çözüldü — string set edilen değerler de çalışıyor |
| 6 | Aylık seri dialect'e göre seçilir (`date_trunc` postgres / `strftime` sqlite) | Çözüldü — `/admin/dashboard` her iki dalda 200 |
| 7 | `twilio` bağımlılığı eksik | SMS akışı Twilio env'i ile 500 |
| 8 | `sharp` bağımlılığı `apps/api/package.json`'dan kaldırıldı | **Çözüldü** — kullanılmayan bağımlılık temizlendi |
| 9 | `swagger-jsdoc` + `swagger-ui-express` `apps/api/package.json`'dan kaldırıldı | **Çözüldü** — API yalnızca Markdown dosyalarıyla belgeleniyor |
| 10 | `pg`/`pg-hstore` **runtime sürücüsü** (aktif); `sqlite3` yalnız `DB_DIALECT=sqlite` geri dönüşü | Aktif bağımlılık (P1) |
| 11 | `cookie-parser` kullanılmıyor, `optionalAuth` kullanılmıyor, `createProductValidator`/`queryProductValidator` kullanılmıyor | Kısmen çözüldü — `optionalAuth` + iki product validator **kaldırıldı** (2026-11-02, commit `51076e9`); `cookie-parser` hâlâ mount edilip okunmuyor |
| 12 | `UPLOAD_DEST` kullanılıyor ama cwd'e göre çözülür | Farklı çalışma diziminde farklı `uploads/` |
| 13 | Multer `fileFilter` reddi `statusCode = 400` ile düşer | Çözüldü — 400 dönüyor |
| 14 | `errorHandler`'daki `err.type === 'validation'` dalı ölü | **Çözüldü (2026-11-02, commit `51076e9`)** — dal silindi (`grep -rn "err.type" apps/api/src` → 0) |
| 15 | User e-posta değişikliği `passwordResetToken` alanını paylaşıyor | İki akış birbirini bozabilir |
| 16 | `sync()` + `ensureColumns()` + `dropBackupTables()` çağrıları kaldırıldı (P1) | Çözüldü — şema yalnız migration'lardan |
| 17 | Runtime DB artık Postgres (`beauty_salon`); `.sqlite` dosyaları yalnız `DB_DIALECT=sqlite` geri dönüşü | Çözüldü — şema karışıklığı kalmadı (P1–P3) |
| 18 | `toSafeJSON()` `passwordResetToken` / expiry alanlarını çıkarmaz | Login/register yanıtlarında hassas alan sızıntısı |
| 19 | `PATCH /users/:id/toggle-active` rol kontrolü yapar, sahiplik kontrolü **yapmıyordu** | **Çözüldü (2026-11-02, commit `2b1677e`, `#5`)** — admin kendi hesabını bu uçtan kapatamaz: `user.id === req.user.id` → 400 (`apps/api/src/controllers/user.controller.js:66-69`) |
| 20 | Settings ayarları hiçbir davranışı etkilemez (`maxLoginAttempts`, `rateLimitingEnabled`, `maintenanceModeEnabled` okunmaz) | Yalnız depolanır/panelde gösterilir |
| 21 | Review görünürlüğü değişince `ratingAvg` yeniden hesaplanmaz | Puan eski değerinde kalır |
| 22 | `staff_services` fiili şemada PK yok | **Bayat (2026-11-02 ölçümü)** — composite PK **var**: `apps/api/src/database/migrations/20240101000006-create-staff-services.js:8,16` (`staff_id` + `service_id` ikisi de `primaryKey`) + `apps/api/src/models/StaffService.js:9,15`. Bu hata sınıfı yalnız SQLite'a özgüydü (`20240101000012-fix-favorites-primary-key.js:5-11`); runtime Postgres olduğu için çift kayıt unique ihlaline düşer |
| 23 | `POST /salons/:id/staff`, `/services`, `/products` body doğrulanmaz | **Çözüldü** — `createStaffValidator`, `createServiceValidator`, `createProductValidator` (ve eşleşen `update*Validator`lar) eklendi, 400 alan mesajı döner; `SALON_OWNER \| ADMIN` yetkili |
| 24 | `querySalonValidator` `sortBy`, `priceRange`, `categoryId`, `verified` doğrulamaz | **Çözüldü (2026-11-02, commit `51076e9`)** — beyaz liste eklendi: `sortBy` ∈ `rating`\|`newest`, `priceRange` int 1–3, `categoryId` UUID, `verified` ∈ `true`\|`false`; geçersiz değer 400 (`apps/api/src/validators/salon.validator.js:26-37`) |
| 25 | `GET /` endpoint listesi eksik (`/staff`, `/upload`, `/admin`) | **Çözüldü (2026-11-02, commit `51076e9`)** — liste ve mount'lar artık **tek kaynaktan** (`apps/api/src/routes/route-table.js` `ROUTES` tablosu) üretiliyor; 14 prefix: `/auth`, `/users`, `/salons`, `/staff`, `/services`, `/categories`, `/appointments`, `/reviews`, `/favorites`, `/upload`, `/admin`, `/notifications`, `/products`, `/settings` |
| 26 | Rate limit testte kapalı, production'ta açık | 429 davranışı test edilmiyor |
| 17 | Migration'lar ile model tanımları uyuşmuyor (nullable, JSONB, DECIMAL) | Şema tutarsızlığı |
| 18 | `toJSON()` bazı alanları iki kez basar (`ownerId` + `owner_id`) | İstemci kafa karışıklığı |
| 19 | Notification üreten kod yok | Bildirim sistemi salt okunur |
| 20 | `change-password` min 6 vs register min 8 | **Çözüldü** — `changePasswordValidator` ile min 8 |
| 21 | `DELETE /categories/:id` hard delete, diğerleri soft delete | **Çözüldü** — transaction içinde `isActive: false` pasifleştirmesi |
| 22 | `service.routes` aynı controller'ı iki farklı yola mount ediyor | `/services/salons/:salonId/services` yayınlanan yol olarak korunur; kanonik rota ile aynı `SALON_OWNER \| ADMIN` yetkisi ve gövde doğrulamasına sahiptir |

---

## 17. Hızlı Başlangıç (curl)

```bash
BASE=http://localhost:3200/api/v1   # .env default 3000; bu makinede 3200 kullanılıyor

# Health
curl $BASE/health

# Kayıt + token
TOKEN=$(curl -s -X POST $BASE/auth/register -H 'Content-Type: application/json' \
  -d '{"email":"doc@example.com","password":"Test1234a","fullName":"Doc User"}' \
  | node -e "let d='';process.stdin.on('data',c=>d+=c).on('end',()=>console.log(JSON.parse(d).data.accessToken))")

# Kategoriler
curl -s $BASE/categories

# Salon listesi
curl -s "$BASE/salons?city=%C4%B0stanbul&sortBy=rating&limit=5"

# Yakındaki salonlar
curl -s "$BASE/salons/nearby?latitude=41.04&longitude=29.00&radius=5"

# Uygun slotlar
curl -s "$BASE/appointments/available-slots?salonId=<id>&staffId=<id>&serviceId=<id>&date=2026-10-20"

# Randevu
curl -s -X POST $BASE/appointments -H "Authorization: Bearer $TOKEN" -H 'Content-Type: application/json' \
  -d '{"salonId":"<id>","staffId":"<id>","serviceId":"<id>","date":"2026-10-20","startTime":"10:00","note":"İlk randevu"}'

# Dosya yükleme
curl -s -X POST $BASE/upload/single -H "Authorization: Bearer $TOKEN" -F "file=@logo.png"
```

---

## 18. Dokümantasyon Notu

Bu dosya `apps/api/` kodunun gerçek davranışını esas alır; **2026-11-02** doğrulamasıyla hizalandı (canlı probe + `npm test` → 357 passing, `npm run migrate:status` → 17/17 `up`, şema `beauty_salon` Postgres üzerinden). Modüler ayrıntılı set: `docs/api/`.

2026-10-12 öncesindeki sürümde şema tablolarındaki `nullable` bilgileri hatalıydı, `Notifications` ve `Products` endpoint'leri eksikti ve son ~120 satır kopyalanmış "JWT doğrulama" metinlerinden oluşuyordu. Eski hali `docs/BACKEND-API.md.bak` içinde duruyor (gereksizse silinebilir).

`apps/api/CLAUDE.md` ile hâlâ çelişen noktalar: `available-slots` auth gerektirmez, `Notifications`/`Products`/`Settings` endpoint'leri CLAUDE.md'de listelenmemiştir, CLAUDE.md `cors()` originlerini sabit listeler ama kod `ALLOWED_ORIGINS` env'ini kullanır. DB tarafında çelişki kalmadı: CLAUDE.md de Postgres + migration şeması diyor (DB-001 P6, 2026-11-02).
