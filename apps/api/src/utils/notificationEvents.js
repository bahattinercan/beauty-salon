const { Op } = require('sequelize');
const { Notification } = require('../models');

/**
 * #4 — Olay bildirimleri.
 *
 * `data.event` anahtarı istemcinin yerelleştirme anahtarıdır (salon_app
 * `data.event`e bakıp başlık/gövdeyi aktif dilde kurar); sunucu metni, API'nin
 * diğer kullanıcı metinleri gibi Türkçe varsayılandır.
 */
const NOTIFICATION_EVENTS = {
  APPOINTMENT_CREATED: 'appointment.created',
  APPOINTMENT_CANCELLED: 'appointment.cancelled',
  REVIEW_CREATED: 'review.created',
};

// Notification.type ENUM'u olayla birebir eşlenir (şema değişikliği yok).
const TYPE_BY_EVENT = {
  [NOTIFICATION_EVENTS.APPOINTMENT_CREATED]: 'APPOINTMENT',
  [NOTIFICATION_EVENTS.APPOINTMENT_CANCELLED]: 'APPOINTMENT',
  [NOTIFICATION_EVENTS.REVIEW_CREATED]: 'REVIEW',
};

/**
 * Aynı olay + aynı alıcı için kayıt daha önce oluşturulmuş mu?
 *
 * Bu değişiklikte migration yok (unique index eklenemez), bu yüzden kontrol
 * yazmadan önce okuma ile yapılır. Postgres'te JSONB `@>` operatörü adayları
 * daraltır; kesin karşılaştırma JS'te kalır, böylece SQLite geri dönüş yolu da
 * doğru çalışır.
 */
const alreadyNotified = async (userId, type, event, eventId) => {
  const where = { userId, type };
  if (Notification.sequelize.getDialect() === 'postgres') {
    where.data = { [Op.contains]: { eventId } };
  }
  const rows = await Notification.findAll({ where, attributes: ['id', 'data'] });
  return rows.some(
    (row) => row.data && row.data.event === event && row.data.eventId === eventId
  );
};

/**
 * Olay için salon sahibine TEK bildirim yazar (#4).
 *
 * Alıcı kuralı: olayın ait olduğu salonun sahibi (`salon.ownerId`) — bu
 * denetleyicilerdeki yetki kontrollerinin karşılaştırdığı aynı kullanıcı. Yeni
 * rol/uç uydurulmaz. Şu durumlarda yazmaz ve `null` döner:
 * - salon yok ya da sahibi yok,
 * - olayı yapan kişi salon sahibinin kendisi (kendi işlemi için bildirim yok),
 * - aynı olay + alıcı için kayıt zaten var (yinelenen bildirim yok).
 */
const notifySalonOwner = async ({ salon, actorId, event, eventId, title, body, data }) => {
  const type = TYPE_BY_EVENT[event];
  if (!salon || !salon.ownerId || !type) return null;
  if (actorId && salon.ownerId === actorId) return null;
  if (await alreadyNotified(salon.ownerId, type, event, eventId)) return null;

  return Notification.create({
    userId: salon.ownerId,
    title,
    body,
    type,
    data: { event, eventId, salonId: salon.id, ...(data || {}) },
  });
};

module.exports = { NOTIFICATION_EVENTS, notifySalonOwner };
