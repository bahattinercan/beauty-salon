const router = require('express').Router();
const staffController = require('../controllers/staff.controller');
const { authenticate, authorize } = require('../middlewares/auth');
const { applyUuidParams } = require('../validators/uuid.validator');

// Geçersiz UUID -> 404 (Postgres uuid kolonunda 500'e düşmesin)
applyUuidParams(router, { id: 'Çalışan bulunamadı' });

router.patch('/:id', authenticate, authorize('SALON_OWNER'), staffController.update);
router.delete('/:id', authenticate, authorize('SALON_OWNER'), staffController.remove);

module.exports = router;
