// Yazma uçlarında gövde beyaz listesi (#11, #14).
//
// Denetleyiciler `...req.body` yayılımı yerine bu yardımcıyı kullanır: istemci
// yalnız açıkça izin verilen kolonları yazabilir, sahiplik/koruma alanları
// (ownerId, salonId, isVerified, ratingAvg, reviewCount, ...) gövdeyle asla
// değişmez.

// Yalnız `allowedFields` içindeki ve gövdede gerçekten bulunan alanları kopyalar.
// Bulunmayan alan payload'a girmez, böylece PATCH kısmi güncelleme davranışı korunur.
const pickWritableFields = (body, allowedFields) => {
  const source = body && typeof body === 'object' && !Array.isArray(body) ? body : {};
  return allowedFields.reduce((payload, field) => {
    if (Object.prototype.hasOwnProperty.call(source, field)) {
      payload[field] = source[field];
    }
    return payload;
  }, {});
};

const isNumericValue = (value) => {
  if (typeof value === 'number') return Number.isFinite(value);
  if (typeof value === 'string' && value.trim() !== '') return Number.isFinite(Number(value));
  return false;
};

// Rota üzerinde express-validator olmayan uçlar için alan bazlı 400 mesajları.
// `messages`: { alanAdi: 'mesaj' }. Dönen dizi validate middleware'iyle aynı
// `errors` biçiminde kullanılır.
const numericFieldErrors = (payload, messages) => {
  const errors = [];
  Object.entries(messages).forEach(([field, message]) => {
    if (Object.prototype.hasOwnProperty.call(payload, field) && !isNumericValue(payload[field])) {
      errors.push(message);
    }
  });
  return errors;
};

module.exports = { pickWritableFields, numericFieldErrors };
