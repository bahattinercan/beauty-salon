const router = require('express').Router();
const salonController = require('../controllers/salon.controller');
const staffController = require('../controllers/staff.controller');
const serviceController = require('../controllers/service.controller');
const productController = require('../controllers/product.controller');
const appointmentController = require('../controllers/appointment.controller');
const { authenticate, authorize } = require('../middlewares/auth');
const { createSalonValidator, querySalonValidator, nearbyValidator, updateSalonValidator } = require('../validators/salon.validator');
const { authenticateWhenIncludeInactive } = require('./guards');
const { applyUuidParams } = require('../validators/uuid.validator');
const { paginationRules } = require('../utils/pagination');
const { createStaffValidator } = require('../validators/staff.validator');
const { createServiceValidator } = require('../validators/service.validator');
const { createProductValidator } = require('../validators/product.validator');
const { query } = require('express-validator');
const validate = require('../middlewares/validate');

// Geçersiz UUID -> 404 (Postgres uuid kolonunda 500'e düşmesin)
applyUuidParams(router, { id: 'Salon bulunamadı', salonId: 'Salon bulunamadı' });

// Public salon endpoints
router.get('/', querySalonValidator, validate, salonController.getAll);
router.get('/nearby', nearbyValidator, validate, salonController.getNearby);
router.get('/owner/my-salons', authenticate, authorize('SALON_OWNER'), salonController.getMySalons);
router.get('/:id', salonController.getById);

// Salon CRUD (owner)
router.post('/', authenticate, authorize('SALON_OWNER'), createSalonValidator, validate, salonController.create);
router.patch('/:id', authenticate, authorize('SALON_OWNER', 'ADMIN'), updateSalonValidator, validate, salonController.update);
router.delete('/:id', authenticate, authorize('SALON_OWNER', 'ADMIN'), salonController.remove);

// Admin: salon onay
router.patch('/:id/verify', authenticate, authorize('ADMIN'), salonController.verify);

// E-posta değişikliği (OTP akışı)
router.post('/:id/request-email-change', authenticate, authorize('SALON_OWNER'), salonController.requestEmailChange);
router.post('/:id/confirm-email-change', authenticate, authorize('SALON_OWNER'), salonController.confirmEmailChange);

// Telefon değişikliği (OTP akışı)
router.post('/:id/request-phone-change', authenticate, authorize('SALON_OWNER'), salonController.requestPhoneChange);
router.post('/:id/confirm-phone-change', authenticate, authorize('SALON_OWNER'), salonController.confirmPhoneChange);

// Staff sub-routes
// #15: includeInactive bayrağı salon sahibi kimliği ister; bayraksız istek public kalır.
router.get('/:salonId/staff', authenticateWhenIncludeInactive, staffController.getBySalon);
router.post('/:salonId/staff', authenticate, authorize('SALON_OWNER', 'ADMIN'), createStaffValidator, validate, staffController.create);

// Service sub-routes
router.get('/:salonId/services', authenticateWhenIncludeInactive, serviceController.getBySalon);
router.post('/:salonId/services', authenticate, authorize('SALON_OWNER', 'ADMIN'), createServiceValidator, validate, serviceController.create);

// Product sub-routes (salon-scoped)
router.get('/:salonId/products', productController.getBySalon);
router.post('/:salonId/products', authenticate, authorize('SALON_OWNER', 'ADMIN'), createProductValidator, validate, productController.create);

// Customer sub-routes (#2) — salonun randevu geçmişinden türetilir.
// `search` filtresi + sayfalama kuralları burada tanımlı: salon.validator.js başka
// bir dalganın dosyası, uç ise yalnız bu router'da kullanılıyor.
const salonCustomersQueryValidator = [
  ...paginationRules,
  query('search')
    .optional()
    .trim()
    .isLength({ max: 100 })
    .withMessage('search en fazla 100 karakter olabilir'),
];
router.get(
  '/:salonId/customers',
  authenticate,
  authorize('SALON_OWNER', 'ADMIN'),
  salonCustomersQueryValidator,
  validate,
  appointmentController.getSalonCustomers
);

module.exports = router;
