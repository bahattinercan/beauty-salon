const router = require('express').Router();
const serviceController = require('../controllers/service.controller');
const { authenticate, authorize } = require('../middlewares/auth');
const { authenticateWhenIncludeInactive } = require('./guards');
const { applyUuidParams } = require('../validators/uuid.validator');
const { createServiceValidator, updateServiceValidator } = require('../validators/service.validator');
const validate = require('../middlewares/validate');

// Geçersiz UUID -> 404 (Postgres uuid kolonunda 500'e düşmesin)
applyUuidParams(router, { id: 'Hizmet bulunamadı', salonId: 'Salon bulunamadı' });

// Salon service endpoints
router.get('/salons/:salonId/services', authenticateWhenIncludeInactive, serviceController.getBySalon);
router.post('/salons/:salonId/services', authenticate, authorize('SALON_OWNER', 'ADMIN'), createServiceValidator, validate, serviceController.create);

// Service CRUD (individual endpoints)
router.get('/:id', serviceController.getById);
router.patch('/:id', authenticate, authorize('SALON_OWNER', 'ADMIN'), updateServiceValidator, validate, serviceController.update);
router.delete('/:id', authenticate, authorize('SALON_OWNER', 'ADMIN'), serviceController.remove);

module.exports = router;
