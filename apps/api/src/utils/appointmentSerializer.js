const { AppointmentService, Service } = require('../models');

/**
 * Randevu yanıtlarını tek biçime getirir.
 *
 * Sözleşme: `services[]` (seçim sırasına göre), `totalPrice`,
 * `totalDurationMinutes` ve geriye dönük uyumluluk için `service` (ilk hizmet).
 * `items` (bağlantı satırları) yanıttan çıkarılır — istemciler düz listeyi okur.
 */
const toNumber = (value, fallback = 0) => {
  if (value === null || value === undefined) return fallback;
  const parsed = Number(value);
  return Number.isFinite(parsed) ? parsed : fallback;
};

const normalizeService = (service) => (service ? {
  id: service.id,
  name: service.name ?? null,
  price: toNumber(service.price),
  durationMinutes: toNumber(service.durationMinutes),
} : null);

const serializeAppointment = (appointment) => {
  const plain = typeof appointment.toJSON === 'function' ? appointment.toJSON() : appointment;
  const rawItems = Array.isArray(plain.items) ? plain.items : [];
  const items = [...rawItems].sort((a, b) => toNumber(a.position) - toNumber(b.position));

  let services = items
    .map((item) => normalizeService({
      id: item.serviceId ?? item.service?.id,
      name: item.service?.name ?? null,
      price: item.price,
      durationMinutes: item.durationMinutes,
    }))
    .filter(Boolean);

  // Bağlantı satırı yoksa (eski kayıt) ana hizmete düş.
  if (services.length === 0 && plain.service) services = [normalizeService(plain.service)];

  const totalPrice = plain.totalPrice != null
    ? toNumber(plain.totalPrice)
    : services.reduce((sum, service) => sum + service.price, 0);
  const totalDurationMinutes = plain.totalDurationMinutes != null
    ? toNumber(plain.totalDurationMinutes)
    : services.reduce((sum, service) => sum + service.durationMinutes, 0);

  const { items: _items, service: _service, ...rest } = plain;

  return {
    ...rest,
    services,
    service: services[0] ?? null,
    totalPrice,
    totalDurationMinutes,
  };
};

/**
 * Bağlantı satırları `separate: true` ile ayrı sorguda çekilir: `findAndCountAll`
 * + `limit` kullanan uçlarda hasMany join'i satırları çoğaltıp sayfalamayı
 * bozardı; ayrı sorgu tek sorguluk N+1 üretmez.
 */
const appointmentItemsInclude = {
  model: AppointmentService,
  as: 'items',
  separate: true,
  order: [['position', 'ASC']],
  include: [{ model: Service, as: 'service', attributes: ['id', 'name'] }],
};

module.exports = { serializeAppointment, appointmentItemsInclude };
