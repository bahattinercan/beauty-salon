# Plan 7 — `Setting` değerlerinin davranışa bağlanması (#13)

> **Durum:** İLK DİLİM UYGULANDI (4 anahtar bağlı, 8 anahtar display-only) · **Tarih:** 2026-12-06 · **Güncelleme:** 2026-12-07
> **Kapsam:** yalnız `apps/api` (admin panel / Flutter istemcileri kapsam dışı; sözleşme değişirse ayrı karar gerekir).
> **Doğrulama komutu:** `cd apps/api && bash scripts/db-ready.sh && npm test` (Windows'ta `node --env-file=.env.test` kullanılır) veya `~/.pi/agent/bin/verify.sh apps/api`

---

## 1. Sorun ve mevcut durum (kanıtlı)

`Setting` modeli ve `/settings` uçları yalnızca key/value JSON saklar ve okur; kayıtlı hiçbir ayar anahtarı sunucu tarafında herhangi bir çalışma zamanı davranışını değiştirmez.

### Kanıt (`path:line`)

- **Model:** `apps/api/src/models/Setting.js:5-18` — `key` (`STRING`, PK), `value` (`JSON`, `allowNull: false`), `timestamps: true, updatedAt: false`.
- **Migration:** `apps/api/src/database/migrations/20261102000014-create-settings.js:25-39` — `settings` tablosunu (`key`, `value` JSONB, `created_at`) oluşturur.
- **Seed:** `apps/api/src/seeders/seed.js:29-35` — `settings` varsayılanları bilinçli olarak seed edilmez (`GET /settings` okuma anında `DEFAULTS` ile birleştirir); seed sonrası tablo 0 satırdır.
- **Route:** `apps/api/src/routes/settings.routes.js:5-8` — `authenticate`, `authorize('ADMIN')` arkasında `GET /` (`getSettings`) ve `PUT /` (`updateSettings`).
- **Controller ve tanımlı 11 anahtar:** `apps/api/src/controllers/settings.controller.js:5-17`:
  1. `platformName`: `'Beauty Salon'`
  2. `contactEmail`: `'info@beautysalon.com'`
  3. `supportPhone`: `''`
  4. `maxLoginAttempts`: `5`
  5. `tokenDuration`: `'30'` (doğrulama listesi: `'15'`, `'30'`, `'60'`, `'120'`, `:35`)
  6. `rateLimitingEnabled`: `true`
  7. `emailNotificationsEnabled`: `true`
  8. `newSalonNotificationsEnabled`: `true`
  9. `newReviewNotificationsEnabled`: `true`
  10. `maintenanceModeEnabled`: `false`
  11. `language`: `'system'` (`'tr'`, `'en'`, `'system'`, `:20`)
- **Doğrulama:** `apps/api/src/controllers/settings.controller.js:53-115,135-147` — `PUT /settings` bilinen anahtarları doğrular ve geçersiz gövdede 400 döner; ancak `Object.entries(body)` (`:145-147`) beyaz liste filtresi uygulamadığı için bilinmeyen anahtarlar da `Setting.upsert` ile yazılabilir.

### Tüketim taraması (salt okuma kanıtı)

`apps/api/src/` altında tüm `Setting` ve anahtar kullanımları taranmıştır:

```sh
rg -n "Setting|settings" apps/api/src/
rg -n "platformName|contactEmail|supportPhone|maxLoginAttempts|tokenDuration|rateLimitingEnabled|emailNotificationsEnabled|newSalonNotificationsEnabled|newReviewNotificationsEnabled|maintenanceModeEnabled" apps/api/src/
rg -n "\blanguage\b" apps/api/src/
```

Sonuç:
- `Setting` modeli yalnızca `apps/api/src/models/index.js:14,121` ve `apps/api/src/controllers/settings.controller.js:1,120,146,149` içinde geçer.
- 11 anahtarın hiçbiri `apps/api/src/` içinde `settings.controller.js` dışında tek bir dosyada bile okunmaz. Mevcut durumda **hiçbir ayar davranışı değiştirmez**.

---

## 2. Alınan kararlar ve bu fazın kapsamı

1. **Şema ve okuma:** Migration eklenmez; mevcut `settings` tablosu yeterlidir. Ayarlar her okumada tek `settings.service.js` üzerinden `DEFAULTS` ile birleştirilir; cache kullanılmaz. Eksik veya geçersiz kayıtlar varsayılana düşer.
2. **Yazma politikası:** `PUT /settings` bilinmeyen anahtarları filtreler. Bilinen anahtarın geçersiz değeri mevcut Türkçe alan mesajıyla 400 döndürür.
3. **Davranışa bağlı anahtarlar:**
   - `maintenanceModeEnabled`: `/api/v1` altında 503; `/health`, `/auth/` ve `/settings/` (ayarları kapatabilmek için `/settings` kökü dahil) muaf.
   - `rateLimitingEnabled`: genel, auth ve refresh limiter'larını açar/kapatır.
   - `maxLoginAttempts`: pozitif tam sayı auth limiter eşiği; satır yok/geçersizse `RATE_LIMIT_AUTH_MAX` env değeri, o da yok/geçersizse 10.
   - `tokenDuration`: erişim JWT süresi dakika; satır yok/geçersizse `JWT_EXPIRATION` env değeri, o da yoksa `15m`.
4. **Bu fazda display-only:** `platformName`, `contactEmail`, `supportPhone`, `language`, `emailNotificationsEnabled`, `newSalonNotificationsEnabled`, `newReviewNotificationsEnabled`. Bildirim bayrakları plan-8 kapsamına bırakılır; bu fazda tüketilmez.
5. **Migration:** `updated_at` veya denetim alanı eklenmez.

---
## 3. Önerilen kapsam

1. **Tek okuma servisi (`settingsService`):** `DEFAULTS` birleştirme, tip/aralık fallback'i ve (kararlaştırılırsa) önbellek invalidation'ı tek bir yardımcı modülde toplanır; `settings.controller.js` ile tüketiciler aynı kaynağı kullanır.
2. **Bilinmeyen anahtar politikası:** Karara göre `validateSettings` yalnız `DEFAULTS` anahtarlarını kabul edecek şekilde sıkılaştırılır.
3. **Davranış bağlantıları (karar verilen anahtarlar için):**
   - Bakım modu middleware'i (`maintenanceModeEnabled`),
   - Auth/rate-limit katmanı (`maxLoginAttempts`, `tokenDuration`, `rateLimitingEnabled`),
   - Bildirim / e-posta kapıları (`newReviewNotificationsEnabled`, `newSalonNotificationsEnabled`, `emailNotificationsEnabled` — `plan-8` ile koordineli).
4. **Testler:** Her bağlanan anahtar için `PUT /settings` sonrası ilgili ucun davranışının değiştiğini ve eksik/varsayılan durumda `DEFAULTS` ile çalıştığını kanıtlayan entegrasyon testleri.

---

## 4. Kabul ölçütleri

1. Davranışa bağlanması kararlaştırılan her anahtar için `apps/api/src/` içinde en az bir aktif tüketim noktası bulunur ve testle doğrulanır.
2. `display-only` olarak bırakılan anahtarlar planda/dokümanda açıkça işaretlenir; sahte veya ölü tüketim bırakılmaz.
3. DB'de satır yokken sistem `DEFAULTS` değerleriyle hatasız çalışır.
4. `cd apps/api && bash scripts/db-ready.sh && npm test` tüm testlerle (0 failing) geçer.

---

## 5. Geri dönüş planı

- Uygulama commit'i tek başına `git revert` ile geri alınabilir; `settings` tablosu şeması değişmediyse migration geri alma gerekmez.
- Migration eklendiyse (ör. `updated_at`), `npx sequelize-cli db:migrate:undo` ile şema eski hâline döndürülür.
- Acil durumda davranış kapıları `PUT /settings` üzerinden varsayılan değerlere çekilerek eski davranışa dönülebilir.
