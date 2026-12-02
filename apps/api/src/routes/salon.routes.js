const router = require('express').Router();
const salonController = require('../controllers/salon.controller');
const staffController = require('../controllers/staff.controller');
const serviceController = require('../controllers/service.controller');
const productController = require('../controllers/product.controller');
const { authenticate, authorize } = require('../middlewares/auth');
const { createSalonValidator, querySalonValidator, nearbyValidator, updateSalonValidator } = require('../validators/salon.validator');
const { authenticateWhenIncludeInactive } = require('./guards');
const { uuidParam } = require('../validators/uuid.validator');
const validate = require('../middlewares/validate');

// Geçersiz UUID -> 404 (Postgres uuid kolonunda 500'e düşmesin)
router.param('id', uuidParam('Salon bulunamadı'));
router.param('salonId', uuidParam('Salon bulunamadı'));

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
router.post('/:salonId/staff', authenticate, authorize('SALON_OWNER'), staffController.create);

// Service sub-routes
router.get('/:salonId/services', authenticateWhenIncludeInactive, serviceController.getBySalon);
router.post('/:salonId/services', authenticate, authorize('SALON_OWNER'), serviceController.create);

// Product sub-routes (salon-scoped)
router.get('/:salonId/products', productController.getBySalon);
router.post('/:salonId/products', authenticate, authorize('SALON_OWNER'), productController.create);

module.exports = router;
