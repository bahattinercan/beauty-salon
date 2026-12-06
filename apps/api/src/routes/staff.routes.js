const router = require('express').Router();
const staffController = require('../controllers/staff.controller');
const { authenticate, authorize } = require('../middlewares/auth');
const { applyUuidParams } = require('../validators/uuid.validator');
const { updateStaffValidator } = require('../validators/staff.validator');
const validate = require('../middlewares/validate');

// Geçersiz UUID -> 404 (Postgres uuid kolonunda 500'e düşmesin)
applyUuidParams(router, { id: 'Çalışan bulunamadı' });

router.patch('/:id', authenticate, authorize('SALON_OWNER', 'ADMIN'), updateStaffValidator, validate, staffController.update);
router.delete('/:id', authenticate, authorize('SALON_OWNER', 'ADMIN'), staffController.remove);

module.exports = router;
