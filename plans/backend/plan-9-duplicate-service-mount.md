# Plan 9 — Yinelenen hizmet route mount'unun (`/services/salons/:salonId/services`) kaldırılması

> **Durum:** PLAN (uygulama ve takvim **henüz onaylanmadı** — mevcut karar yolu **korumaktır**) · **Tarih:** 2026-12-06
> **Kapsam:** `apps/api` + API dokümanları (`docs/`). (Not: Bu plan aşamasında hiçbir dosya değiştirilmez, kaldırma zamanlanmaz.)
> **Doğrulama komutu:** `cd apps/api && bash scripts/db-ready.sh && npm test` (Windows'ta `node --env-file=.env.test` kullanılır) veya `~/.pi/agent/bin/verify.sh apps/api`

---

## 1. Sorun ve mevcut durum (kanıtlı)

Aynı `serviceController.getBySalon` ve `serviceController.create` işleyicileri iki farklı prefix altında yayınlanmaktadır:

- **Kanonik yol (`salon.routes.js`):**
  - `apps/api/src/routes/route-table.js:8` → `/salons`
  - `apps/api/src/routes/salon.routes.js:49-50`:
    - `GET /api/v1/salons/:salonId/services` (`authenticateWhenIncludeInactive`)
    - `POST /api/v1/salons/:salonId/services` (`authenticate`, `authorize('SALON_OWNER', 'ADMIN')`, `createServiceValidator`, `validate`)
- **Yinelenen ikinci mount (`service.routes.js`):**
  - `apps/api/src/routes/route-table.js:10` → `/services`
  - `apps/api/src/routes/service.routes.js:13-14`:
    - `GET /api/v1/services/salons/:salonId/services` (`authenticateWhenIncludeInactive`)
    - `POST /api/v1/services/salons/:salonId/services` (`authenticate`, `authorize('SALON_OWNER', 'ADMIN')`, `createServiceValidator`, `validate`)
- Her iki router da `applyUuidParams(router, { ..., salonId: 'Salon bulunamadı' })` uygular (`salon.routes.js:19`, `service.routes.js:10`).
- **Dokümantasyon:** İkinci mount herkese açık yayınlanan bir yol olarak belgelenmiştir:
  - `docs/api/05-endpoints.md:154-155` (kanonik) ve `:160` (`GET/POST /services/salons/:salonId/services` ikinci mount notu)
  - `docs/BACKEND-API.md:434-435` (kanonik), `:463` (ikinci mount tablosu), `:613` (`createServiceValidator` listesi) ve `:742` (karar #22)
  - `docs/api/11-known-issues.md:294` (#18 çözüm notu)
- **Mevcut tüketici taraması (`apps/`):**
  - `rg -n "services/salons" apps/` → `apps/customer_app`, `apps/salon_app` ve `apps/admin_panel` içinde **0 eşleşme**.
  - Yalnızca `apps/api/tests/` içinde 3 test satırı bu yolu çağırır:
    - `apps/api/tests/uuid-param.test.js:43`
    - `apps/api/tests/service-staff.test.js:222`
    - `apps/api/tests/category.test.js:337`

Mevcut ürün kararı bu yolu **korumaktır** (`docs/BACKEND-API.md:742`). Bu plan, gelecekte kaldırma kararı alınırsa izlenecek güvenli kullanımdan kaldırma (deprecation) ve silme prosedürünü tanımlar.

---

## 2. Açık kararlar

Kaldırma süreci başlatılmadan önce aşağıdaki kararlar verilmelidir:

1. **Kaldırma kararı ve takvim:** `/services/salons/:salonId/services` gerçekten kaldırılacak mı, yoksa geriye dönük uyumluluk için süresiz alias olarak mı kalacak?
2. **Kullanımdan kaldırma penceresi (deprecation window):** Dış tüketiciler varsa duyurudan silmeye kadar kaç sürüm / gün beklenecek?
3. **Geçiş dönemi HTTP davranışı:** Pencere süresince route `200/201` + `Deprecation` / `Sunset` başlıklarıyla mı çalışacak, yoksa `301/308` yönlendirmesi mi yapılacak? (Not: `POST` için `301` gövdeyi/metodu bozabileceği için yalnızca `308` veya header bazlı deprecation uygundur.)

---

## 3. Önerilen kapsam (kaldırma kararı alındığında)

### Faz 1 — Tüketici kontrolü ve gözlem
1. Monorepo içi (`apps/customer_app`, `apps/salon_app`, `apps/admin_panel`) ve varsa dış istemci/script'lerde `/services/salons/` çağrısı olmadığı tekrar doğrulanır.
2. İhtiyaç varsa üretim/erişim loglarında `GET|POST /api/v1/services/salons/*` trafiği izlenir; trafik 0 olmadan Faz 3'e geçilmez.

### Faz 2 — Dokümantasyon ve deprecation penceresi
1. `docs/api/05-endpoints.md:160` ve `docs/BACKEND-API.md:463,613,742` üzerinde yol **deprecated** olarak işaretlenir ve kanonik `/salons/:salonId/services` yoluna yönlendirilir.
2. Kararlaştırılan pencere boyunca (ör. bir sürüm penceresi) route üzerinde `Deprecation: true` / `Sunset` yanıt başlığı veya uyarı logu eklenebilir.

### Faz 3 — Route ve testlerin kaldırılması
1. `apps/api/src/routes/service.routes.js:13-14` satırları kaldırılır; `salonId` artık bu router'da kullanılmayacaksa `:10` `applyUuidParams` içinden `salonId` anahtarı ve kullanılmayan `authenticateWhenIncludeInactive` / `createServiceValidator` importları temizlenir.
2. `apps/api/tests/uuid-param.test.js:43`, `apps/api/tests/service-staff.test.js:222` ve `apps/api/tests/category.test.js:337` kanonik `/api/v1/salons/:salonId/services` yoluna taşınır veya kaldırılma beklentisiyle (404) güncellenir.
3. `docs/api/05-endpoints.md`, `docs/BACKEND-API.md` ve `docs/api/11-known-issues.md` içindeki aktif yol ifadeleri kaldırılır/tarihçeye alınır.

### Kaldırma sonrası eski istemci için ne kırılır?
- `GET /api/v1/services/salons/:salonId/services` ve `POST /api/v1/services/salons/:salonId/services` çağrısı yapan güncellenmemiş bir istemci artık **404 Not Found** alır (Express varsayılan 404 yanıtı; `plan-6`'da belirtildiği üzere JSON 404 handler yoksa HTML döner).
- Kanonik `GET/POST /api/v1/salons/:salonId/services` uçları etkilenmez.

---

## 4. Kabul ölçütleri (kaldırma tamamlandığında)

1. `rg -n "services/salons" apps/api/src/` → **0** eşleşme.
2. `apps/api/src/routes/service.routes.js` içinde ölü import (`authenticateWhenIncludeInactive`, `createServiceValidator` vb.) kalmaz.
3. Tüm dahili testler kanonik `/api/v1/salons/:salonId/services` yolunu kullanır (veya kaldırılan yolun 404 döndüğünü doğrular) ve `cd apps/api && bash scripts/db-ready.sh && npm test` **0 failing** ile geçer.
4. `docs/api/05-endpoints.md` ve `docs/BACKEND-API.md` kaldırılan yolu aktif endpoint olarak listelemez.

---

## 5. Geri dönüş planı

- Kaldırma commit'i `git revert` ile geri alınarak `apps/api/src/routes/service.routes.js:13-14` mount'u ve test/doküman kayıtları anında eski hâline döndürülebilir.
- Veritabanı şeması veya veri etkilenmediği için migration geri alma adımı yoktur.
