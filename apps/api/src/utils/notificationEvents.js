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
  APPOINTMENT_CONFIRMED: 'appointment.confirmed',
  APPOINTMENT_CANCELLED: 'appointment.cancelled',
  APPOINTMENT_COMPLETED: 'appointment.completed',
  APPOINTMENT_NO_SHOW: 'appointment.no_show',
  REVIEW_CREATED: 'review.created',
  REVIEW_REPLIED: 'review.replied',
};

// Notification.type ENUM'u olayla birebir eşlenir (şema değişikliği yok).
const TYPE_BY_EVENT = {
  [NOTIFICATION_EVENTS.APPOINTMENT_CREATED]: 'APPOINTMENT',
  [NOTIFICATION_EVENTS.APPOINTMENT_CONFIRMED]: 'APPOINTMENT',
  [NOTIFICATION_EVENTS.APPOINTMENT_CANCELLED]: 'APPOINTMENT',
  [NOTIFICATION_EVENTS.APPOINTMENT_COMPLETED]: 'APPOINTMENT',
  [NOTIFICATION_EVENTS.APPOINTMENT_NO_SHOW]: 'APPOINTMENT',
  [NOTIFICATION_EVENTS.REVIEW_CREATED]: 'REVIEW',
  [NOTIFICATION_EVENTS.REVIEW_REPLIED]: 'REVIEW',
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
 * Writes a single in-app notification for an arbitrary recipient (#17).
 *
 * Skips and returns `null` when:
 * - `userId` is missing or `event` has no mapped `Notification.type`,
 * - the recipient is the actor (`userId === actorId`),
 * - the same `(userId, type, event, eventId)` was already recorded.
 */
const notifyUser = async ({ userId, actorId, event, eventId, title, body, data }) => {
  const type = TYPE_BY_EVENT[event];
  if (!userId || !type) return null;
  if (actorId && userId === actorId) return null;
  if (await alreadyNotified(userId, type, event, eventId)) return null;

  return Notification.create({
    userId,
    title,
    body,
    type,
    data: { event, eventId, ...(data || {}) },
  });
};

/**
 * Olay için salon sahibine TEK bildirim yazar (#4).
 *
 * Alıcı kuralı: olayın ait olduğu salonun sahibi (`salon.ownerId`) — bu
 * denetleyicilerdeki yetki kontrollerinin karşılaştırdığı aynı kullanıcı. Yeni
 * rol/uç uydurulmaz.
 */
const notifySalonOwner = async ({ salon, actorId, event, eventId, title, body, data }) => {
  if (!salon || !salon.ownerId) return null;
  return notifyUser({
    userId: salon.ownerId,
    actorId,
    event,
    eventId,
    title,
    body,
    data: { salonId: salon.id, ...(data || {}) },
  });
};

module.exports = { NOTIFICATION_EVENTS, notifySalonOwner, notifyUser };
