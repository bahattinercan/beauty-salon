# Plan 8 — Bildirim üreticisi boşluklarının tamamlanması (#17)

> **Durum:** İLK DİLİM UYGULANDI (müşteri olayları; admin olayları ve kanallar açık) · **Tarih:** 2026-12-06 · **Güncelleme:** 2026-12-07
> **Kapsam:** yalnız `apps/api` (Flutter `customer_app` / `salon_app` ve `admin_panel` istemci değişiklikleri ayrı görevdir).
> **Doğrulama komutu:** `cd apps/api && bash scripts/db-ready.sh && npm test` (Windows'ta `node --env-file=.env.test` kullanılır) veya `~/.pi/agent/bin/verify.sh apps/api`

---

## 1. Sorun ve mevcut durum (kanıtlı)

Eski kayıtlarda bildirim sisteminin tamamen salt okunur olduğu varsayılmıştı; ancak mevcut kod tabanında **salon sahibi için kısmi bir in-app bildirim üreticisi zaten çalışmaktadır**. Buna karşın **müşteri bildirimleri, admin bildirimleri ve in-app dışı teslimat kanalları** henüz yoktur.

### Mevcut model ve uçlar

- **Model:** `apps/api/src/models/Notification.js:4-41` — `id` (UUID), `userId` (`user_id`, UUID, `allowNull: false`), `title` (`STRING`, `allowNull: false`), `body` (`TEXT`, `allowNull: false`), `type` (`ENUM('APPOINTMENT', 'REVIEW', 'ORDER', 'SYSTEM')`, `allowNull: false`), `data` (`JSONB`, `allowNull: true`), `isRead` (`is_read`, `BOOLEAN`, default `false`), `createdAt` (`updatedAt: false`).
- **Migration:** `apps/api/src/database/migrations/20240101000011-create-notifications.js:5-48` — `notifications` tablosu ve `(user_id, is_read)` indeksi.
- **Okuma/güncelleme uçları:** `apps/api/src/controllers/notification.controller.js:6-107` — `getMy` (`GET /notifications`), `getUnreadCount` (`GET /notifications/unread-count`), `markAsRead` (`PATCH /notifications/:id/read`), `markAllAsRead` (`PATCH /notifications/read-all`), `remove` (`DELETE /notifications/:id`).

### Mevcut üretici (yalnız salon sahibi, in-app)

```sh
rg -n "notifySalonOwner|NOTIFICATION_EVENTS" apps/api/src/
```

- **Üretici yardımcı:** `apps/api/src/utils/notificationEvents.js:11-68`:
  - `NOTIFICATION_EVENTS` (`:11-15`): `APPOINTMENT_CREATED` (`'appointment.created'`), `APPOINTMENT_CANCELLED` (`'appointment.cancelled'`), `REVIEW_CREATED` (`'review.created'`).
  - `TYPE_BY_EVENT` (`:18-22`): `APPOINTMENT` ve `REVIEW` enum değerleriyle eşlenir (şema değişikliği yapmaz).
  - `alreadyNotified` (`:32-41`): migration/unique index olmadığı için yazmadan önce okuma ile tekilleştirme yapar (Postgres'te `Op.contains`, SQLite geri dönüşünde JS filtresi).
  - `notifySalonOwner` (`:53-66`): yalnızca `salon.ownerId` kullanıcısına yazar; olayı yapan kişi salon sahibinin kendisiyse (`salon.ownerId === actorId`) veya aynı olay daha önce yazıldıysa `null` döner. `data.event` istemci yerelleştirme anahtarı olarak saklanır (`:7-9`).
- **Çağrı noktaları:**
  - `apps/api/src/controllers/appointment.controller.js:251-265` — `create`: salon sahibine `appointment.created`.
  - `apps/api/src/controllers/appointment.controller.js:560-577` — `updateStatus`: `CANCELLED` geçişinde müşteri/admin iptal ettiyse salon sahibine `appointment.cancelled`.
  - `apps/api/src/controllers/appointment.controller.js:610-624` — `cancel`: müşteri iptal ettiğinde salon sahibine `appointment.cancelled`.
  - `apps/api/src/controllers/review.controller.js:70-84` — `create`: yeni yorumda salon sahibine `review.created`.

### Mevcut olay yüzeyindeki boşluklar (koddan doğrulananlar)

- **Randevu durum değişiklikleri (`appointment.controller.js:533-556`):** `CONFIRMED`, `COMPLETED`, `NO_SHOW` geçişleri ile salon sahibi/admin tarafından yapılan `CANCELLED` geçişinde **müşteriye (`appointment.customerId`)** bildirim üretilmiyor.
- **Yorum yanıtı (`review.controller.js:151-173` — `reply`):** Salon sahibi yoruma yanıt verdiğinde (`PATCH /reviews/:id/reply`) **müşteriye (`review.customerId`)** bildirim üretilmiyor.
- **Admin / sistem olayları:** Yeni salon kaydı veya salon doğrulama (`salon.controller.js` `create` / `verify`) için ne admin'e ne salon sahibine bildirim üretiliyor (`Notification.type` içinde `SYSTEM` değeri mevcut olmasına rağmen kullanılmıyor).
- **Harici kanallar:** E-posta veya push bildirimi (FCM/APNs) gönderen kod yok; yalnızca `notifications` tablosuna in-app kayıt yazılıyor.

---

## 2. Alınan kararlar (ilk dilim)

1. **Yalnızca in-app teslimat:** Bu dilimde e-posta, push bildirimi veya harici kanal soyutlaması yoktur; `notifications` tablosu tek teslimat kanalı olarak kalır.
2. **Alıcı ve olay kapsamı (yalnız müşteri):** İlk dilim yalnızca müşteri alıcısını ve şu beş olayı hedefler:
   - `appointment.confirmed` — durum `CONFIRMED` olduğunda
   - `appointment.cancelled` — salon sahibi veya admin `CANCELLED` yaptığında (müşterinin kendi iptalinde müşteriye bildirim yazılmaz)
   - `appointment.completed` — durum `COMPLETED` olduğunda
   - `appointment.no_show` — durum `NO_SHOW` olduğunda
   - `review.replied` — salon sahibi bir yoruma yanıt verdiğinde
   Admin olayları ve `salon.verified` bu dilimin dışındadır.
3. **Tekilleştirme (idempotency):** Mevcut yazmadan önce okuma (`alreadyNotified`) yaklaşımı korunur; yeni migration veya unique index eklenmez.
4. **Ayar bayrakları bağlanmaz:** `emailNotificationsEnabled`, `newSalonNotificationsEnabled` ve `newReviewNotificationsEnabled` bu dilimde yalnızca görüntüleme amaçlıdır; üreticiyi kapatmaz.
5. **Yerelleştirme sözleşmesi değişmez:** `data.event` istemci yerelleştirme anahtarını taşır; `Notification.type` mevcut ENUM mapping'i (`APPOINTMENT` / `REVIEW`) üzerinden eşlenir; sunucu `title`/`body` metinleri Türkçe varsayılan olarak kalır.
6. **Regresyon kapısı:** Mevcut salon sahibi bildirimleri (`appointment.created`, `appointment.cancelled`, `review.created`) aynı şekilde çalışmaya devam eder.

### Kapsam dışı kalanlar
- Müşteri ve admin için in-app dışı teslimat kanalları (e-posta, push/FCM/APNs) ve kanal soyutlaması
- Ayar bayraklarının (`emailNotificationsEnabled`, `newSalonNotificationsEnabled`, `newReviewNotificationsEnabled`) üretici davranışını yönetmesi
- Admin olayları ve `salon.verified` bildirimleri
- İstemci (`customer_app`, `salon_app`, `admin_panel`) değişiklikleri

---

## 3. Önerilen kapsam (ilk dilim)

1. **Ortak üretici yardımcısı:** `notificationEvents.js` içindeki `notifySalonOwner` deseni genelleştirilerek `notifyUser` (veya `emitNotification`) hâline getirilir; alıcı `actorId` ile aynıysa bildirim üretilmez, `alreadyNotified` korunur.
2. **Müşteri randevu olayları (`appointment.controller.js:514-583`):** `updateStatus` içinde `CONFIRMED`, `CANCELLED` (salon/admin tarafından), `COMPLETED` ve `NO_SHOW` (kararlaştırılanlar) için `appointment.customerId` alıcısına in-app bildirim yazılır.
3. **Müşteri yorum yanıtı olayı (`review.controller.js:151-173`):** `reply` sonrası `review.customerId` alıcısına `REVIEW` tipinde (`review.replied`) in-app bildirim yazılır.
4. **Hata izolasyonu:** Bildirim yazma hatası ana iş akışını (randevu güncelleme / yorum yanıtı) sessizce bozuyor mu yoksa transaction dışında best-effort mu kalacak netleştirilir ve testlenir.
5. **Testler:** `appointment.test.js` ve `review.test.js` (veya `notification.test.js`) içinde yeni olayların tekil bildirim ürettiğini, tekrarlı çağrıda çoğaltmadığını ve kendi aksiyonuna bildirim yazmadığını doğrulayan testler.

---

## 4. Kabul ölçütleri

1. Kararlaştırılan ilk dilim olaylarının her biri ilgili controller aksiyonundan sonra `notifications` tablosunda doğru `userId`, `type` ve `data.event` ile tek kayıt üretir.
2. Aynı olayın yinelenmesi durumunda ikinci bir bildirim satırı oluşmaz.
3. Mevcut salon sahibi bildirimleri (`appointment.created`, `appointment.cancelled`, `review.created`) regresyona uğramaz.
4. `cd apps/api && bash scripts/db-ready.sh && npm test` tüm testlerle (0 failing) geçer.

---

## 5. Geri dönüş planı

- Yeni olay çağrıları ve genelleştirilmiş yardımcı tek commit içinde tutulur; `git revert` ile yalnızca yeni olaylar geri alınabilir, mevcut salon sahibi üreticisi (`notificationEvents.js`) etkilenmez.
- Eğer tekilleştirme için yeni migration eklendiyse, `npx sequelize-cli db:migrate:undo` ile indeks kaldırılır.
