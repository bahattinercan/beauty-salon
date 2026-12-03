const { body, query } = require('express-validator');
const { paginationRules } = require('../utils/pagination');

const MAX_SERVICES_PER_APPOINTMENT = 5;
// Appointment.status ENUM değerleri (src/models/Appointment.js). ENUM kolonuna
// geçersiz değer gitmesi Postgres'te 500 üretiyordu (#17).
const APPOINTMENT_STATUS_VALUES = ['PENDING', 'CONFIRMED', 'CANCELLED', 'COMPLETED', 'NO_SHOW'];
const DATE_ONLY_PATTERN = /^\d{4}-\d{2}-\d{2}$/;

/**
 * Randevu en fazla 5 hizmet içerebilir. `serviceIds` (çoklu) önceliklidir;
 * eski istemciler için `serviceId` (tek) kabul edilmeye devam eder. En az bir
 * hizmet zorunlu, aynı hizmet iki kez seçilemez.
 */
const bodyServiceSelection = [
  body('serviceIds')
    .optional()
    .isArray({ min: 1, max: MAX_SERVICES_PER_APPOINTMENT })
    .withMessage(`1 ile ${MAX_SERVICES_PER_APPOINTMENT} arasında hizmet seçmelisiniz`),
  body('serviceIds.*')
    .optional()
    .isUUID()
    .withMessage('Geçerli bir hizmet ID giriniz'),
  body('serviceId')
    .optional()
    .isUUID()
    .withMessage('Geçerli bir hizmet ID giriniz'),
  body().custom((value) => {
    const ids = Array.isArray(value.serviceIds)
      ? value.serviceIds
      : value.serviceId ? [value.serviceId] : [];
    if (ids.length === 0) throw new Error('En az bir hizmet seçmelisiniz');
    if (new Set(ids).size !== ids.length) throw new Error('Aynı hizmet birden fazla kez seçilemez');
    return true;
  }),
];

const createAppointmentValidator = [
  body('salonId').isUUID().withMessage('Geçerli bir salon ID giriniz'),
  // staffId opsiyonel: verilmezse salon, hizmetlerin tamamını sunan boş bir çalışanı atar
  body('staffId').optional().isUUID().withMessage('Geçerli bir çalışan ID giriniz'),
  // #2 — salon adına randevu: opsiyonel. Verilirse yalnız salon sahibi tarafından
  // ve o salonda randevu geçmişi olan bir müşteri için kabul edilir (handler kontrolü).
  body('customerId').optional().isUUID().withMessage('Geçerli bir müşteri ID giriniz'),
  ...bodyServiceSelection,
  body('date').matches(/^\d{4}-\d{2}-\d{2}$/).withMessage('Tarih YYYY-MM-DD formatında olmalıdır'),
  body('startTime').matches(/^\d{2}:\d{2}$/).withMessage('Saat HH:MM formatında olmalıdır'),
  body('note').optional().trim().isLength({ max: 500 }),
];

const availableSlotsValidator = [
  query('salonId').isUUID().withMessage('Geçerli bir salon ID giriniz'),
  query('staffId').optional().isUUID().withMessage('Geçerli bir çalışan ID giriniz'),
  // Sorguda `serviceIds=a,b` (virgüllü) veya tek `serviceId` kabul edilir
  query('serviceIds').optional().isString().withMessage('Geçerli hizmet ID listesi giriniz'),
  query('serviceId').optional().isUUID().withMessage('Geçerli bir hizmet ID giriniz'),
  query().custom((value) => {
    const raw = value.serviceIds ?? value.serviceId;
    const ids = typeof raw === 'string' ? raw.split(',').filter(Boolean) : [];
    if (ids.length === 0) throw new Error('En az bir hizmet seçmelisiniz');
    if (ids.length > MAX_SERVICES_PER_APPOINTMENT) {
      throw new Error(`Bir randevuda en fazla ${MAX_SERVICES_PER_APPOINTMENT} hizmet seçilebilir`);
    }
    const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
    if (ids.some((id) => !uuid.test(id))) throw new Error('Geçerli bir hizmet ID giriniz');
    return true;
  }),
  query('date').matches(/^\d{4}-\d{2}-\d{2}$/).withMessage('Tarih YYYY-MM-DD formatında olmalıdır'),
];

// GET /appointments/my — sayfalama + durum filtresi (#17)
const myAppointmentsQueryValidator = [
  ...paginationRules,
  query('status').optional().isIn(APPOINTMENT_STATUS_VALUES)
    .withMessage(`status ${APPOINTMENT_STATUS_VALUES.join(', ')} değerlerinden biri olmalıdır`),
];

// GET /appointments/salon/:salonId — sayfalama + tarih/durum filtreleri (#17).
// `date`, `from`, `to` DATEONLY kolonuna gider: biçimsiz değer eskiden 500 üretiyordu.
const salonAppointmentsQueryValidator = [
  ...paginationRules,
  query('status').optional().isIn(APPOINTMENT_STATUS_VALUES)
    .withMessage(`status ${APPOINTMENT_STATUS_VALUES.join(', ')} değerlerinden biri olmalıdır`),
  query('date').optional().matches(DATE_ONLY_PATTERN)
    .withMessage('date YYYY-MM-DD biçiminde olmalıdır'),
  query('from').optional().matches(DATE_ONLY_PATTERN)
    .withMessage('from YYYY-MM-DD biçiminde olmalıdır'),
  query('to').optional().matches(DATE_ONLY_PATTERN)
    .withMessage('to YYYY-MM-DD biçiminde olmalıdır'),
  // Aralık ya iki uçla ya hiç verilmez; tek uç sessizce yok sayılmaz.
  query().custom((value) => {
    const { from, to } = value;
    if ((from && !to) || (!from && to)) {
      throw new Error('Tarih aralığı için from ve to birlikte verilmelidir');
    }
    // YYYY-MM-DD sözlük sırası kronolojik sıradır
    if (from && to && DATE_ONLY_PATTERN.test(from) && DATE_ONLY_PATTERN.test(to) && to < from) {
      throw new Error('to, from değerinden önce olamaz');
    }
    return true;
  }),
];

module.exports = {
  createAppointmentValidator,
  availableSlotsValidator,
  myAppointmentsQueryValidator,
  salonAppointmentsQueryValidator,
  APPOINTMENT_STATUS_VALUES,
  MAX_SERVICES_PER_APPOINTMENT,
};
