const router = require('express').Router();
const favoriteController = require('../controllers/favorite.controller');
const { authenticate } = require('../middlewares/auth');
const { applyUuidParams } = require('../validators/uuid.validator');

// Geçersiz UUID -> 404 (Postgres uuid kolonunda 500'e düşmesin)
applyUuidParams(router, { salonId: 'Salon bulunamadı' });

router.get('/', authenticate, favoriteController.getMyFavorites);
router.post('/:salonId', authenticate, favoriteController.toggle);
router.get('/:salonId/check', authenticate, favoriteController.check);

module.exports = router;
