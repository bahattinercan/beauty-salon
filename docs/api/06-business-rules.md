# 06 — Business rules (verified against the code)

Every claim below names the file and line that implements it. When a rule was fixed by a
closed record in [`11-known-issues.md`](11-known-issues.md), the record number is cited so the
old behaviour cannot be reintroduced.

## Appointment creation (`src/controllers/appointment.controller.js → create`, line 69)

Order matters — the checks run in this sequence:

1. **Services:** `serviceIds` (multiple) or `serviceId` (single, legacy) are resolved and loaded
   with `Service.findAll`; every service must exist and be `isActive` → otherwise 404 `Hizmet bulunamadı`.
   At most 5 services per appointment.
2. **Past date:** `date < today` → 400 `Geçmiş bir tarihe randevu alınamaz`.
3. **endTime:** computed as `startTime + Σ durationMinutes` and returned as `HH:MM` (the client never sends it).
4. **Salon:** must be `isActive && isVerified` → otherwise 404 `Salon bulunamadı veya aktif değil`.
5. **Salon coherence:** every selected service must belong to the appointment's salon → 400
   `Seçilen hizmetlerden biri bu salona ait değil` (`appointment.controller.js:120`, record #7); a provided
   `staffId` must belong to that salon → 400 `Seçilen çalışan bu salona ait değil`
   (`appointment.controller.js:125`, record #7).
6. **Working hours:** `workingHours[dayOfWeek]` must exist and satisfy `open ≤ start` and
   `start + Σ duration ≤ close`; a missing day definition is a **closed day** and is rejected with
   400 `Salon seçilen gün kapalı, randevu alınamaz` (`appointment.controller.js:131`, record #9).
7. **Staff:**
   - The candidate pool is `staffServingAllServices()` (`appointment.controller.js:46`): active staff of
     that salon who offer **all** selected services (`fullName ASC`).
   - A provided `staffId` must be in the pool → otherwise 400 `Bu çalışan seçilen hizmetlerin tamamını sunmuyor`.
   - Without `staffId` ("any staff") the first free candidate is assigned; if none is free → 409
     `Seçilen hizmetlerin tamamını sunan hiçbir çalışan bu saatte boş değil`.
8. **Conflict:** an overlapping `PENDING`/`CONFIRMED` appointment for the same staff → 409.
9. **Creation:** `status = PENDING`, 201.

## Slot generation (`getAvailableSlots`, line 222)

- Slots are generated every **30 min** between the salon's `open` and `close` for that day.
- Only slots satisfying `min + Σ durationMinutes ≤ close` are listed.
- Slots overlapping `PENDING`/`CONFIRMED` appointments are returned with `available: false`.
- A closed day, or a day without `open`, returns `[]`.
- Response: `[{ "time": "09:00", "available": true }, ...]`.
- `staffId` is optional but validated: the pool is the capable-staff set from
  `staffServingAllServices()` (`appointment.controller.js:262`) — staff who offer every selected
  service. Without `staffId` the whole pool is considered; if the pool is empty the response is `[]`.
  This is **not** "all staff of the salon" (record #8).
- The route has **no** `authenticate` → public.

## Status transitions

```
PENDING   → CONFIRMED | CANCELLED
CONFIRMED → COMPLETED | CANCELLED | NO_SHOW
COMPLETED / CANCELLED / NO_SHOW → terminal (400 "Bu randevu üzerinde işlem yapılamaz")
```

- `COMPLETED` is only allowed once `date + endTime` has passed → otherwise 400.
- Status changes require SALON_OWNER (ownership) or ADMIN.
- Cancel (`/cancel`) is for the customer: the appointment must be theirs and be `PENDING`/`CONFIRMED`;
  `reason` is optional and stored as `cancellationReason`.

## Reviews and rating

Conditions: the appointment exists (404), is `COMPLETED` (400), belongs to the reviewer (403), and
has no review yet (400).

Review and salon rating are written in the **same transaction** (`review.controller.js:28`):

```
ratingAvg   = round(AVG(visible ratings) * 10) / 10
reviewCount = COUNT(visible ratings)
```

Only `isVisible = true` reviews count. Hiding or showing a review from the admin panel
**recomputes** the rating inside the same transaction (`review.controller.js:155-180`, record #10), and
`DELETE /admin/reviews/:id` recomputes it as well (`admin.controller.js → deleteReview`).

Response: returned together with `customer` (`id, fullName, avatarUrl`).

## Delete policy

| Entity | Delete |
|---|---|
| Salon | `isActive = false` |
| Staff | `isActive = false` |
| Service | `isActive = false` |
| Product | `isActive = false` |
| Category | **Hard delete** (`destroy()`) |
| Notification | Hard delete |
| Review | Admin `DELETE /admin/reviews/:id` removes the row and recomputes the rating; `PATCH /reviews/:id/toggle-visibility` only flips `isVisible` |

List endpoints return only `isActive = true` rows; the detail endpoints (`/services/:id`,
`/products/:id`) return soft-deleted rows too.

## Ownership rules

| Resource | Check |
|---|---|
| Salon | `ownerId === req.user.id` (ADMIN also passes for PATCH/DELETE) |
| Staff / Service / Product | `salon.ownerId === req.user.id` (ADMIN does **not** pass) |
| Appointment status | `salon.ownerId === req.user.id` or ADMIN |
| Appointment cancel | `customerId === req.user.id` |
| Review reply | `salon.ownerId === req.user.id` |
| Notification | `user_id === req.user.id` |
| Salon appointment list (`/appointments/salon/:salonId`) | SALON_OWNER only for own salon, ADMIN for any salon; a foreign salon returns 403 `Bu salonun randevularını görüntüleme yetkiniz yok` (`appointment.controller.js:345`, record #1) |

## Malformed path parameters

Every router with a `uuid` path parameter registers `applyUuidParams(router, { ... })`
(`src/validators/uuid.validator.js`). A non-UUID `:id` / `:salonId` / `:staffId` answers
**404 with the resource message** (`Hizmet bulunamadı`, `Ürün bulunamadı`, …) before the controller
runs, so a malformed id can no longer reach a Postgres `uuid` column and surface as 500. As a
second line of defence `errorHandler.js` maps Postgres data-exception codes (`22P02`, `22007`,
`22008`, `22003`) to 400 instead of 500 (record #16).

## Near-by (salons near a point)

- Bounding box: `radius / 111.32` degrees.
- Haversine (R = 6371 km), rounded to 2 decimals.
- Only `isActive && isVerified`.
- Results sorted by distance, then paginated in memory (`slice`).

## Pagination

`src/utils/pagination.js` is the single source (record #17):

- `parsePagination(page, limit)`: `page ≥ 1` (default **1**), `limit` 1–100 (default **20**),
  `limit` is capped at 100 and `offset` is derived. A non-numeric value falls back to the default,
  so `NaN` never reaches a Sequelize query.
- `paginationRules` + the `validate` middleware make `GET /appointments/my`,
  `GET /appointments/salon/:salonId`, `GET /reviews/my` and `GET /reviews/salon/:salonId` answer
  **400** with a field message for `?page=abc` / `?limit=abc`.
- The same validators reject a non-enum `?status`, and a `date`/`from`/`to` that is not
  `YYYY-MM-DD`; `from`/`to` must be sent together and `to >= from`.
- `GET /appointments/my`, `GET /appointments/salon/:salonId` and `GET /reviews/my` return the list
  in `data` and counts in `meta` (`total`, `page`, `limit`, `totalPages`); `GET /reviews/salon/:salonId`
  keeps its nested `data.data` + `data.meta` envelope.
- `nearby` paginates in memory.

## OTP rules

- 6-digit `crypto.randomInt(100000, 999999)`.
- Hashed with bcrypt(10); only the hash is stored.
- Valid for 10 minutes; expired values are cleared.
- Changing e-mail/phone to the current value → 400.
- On e-mail change the new address must not belong to another user → 409.
