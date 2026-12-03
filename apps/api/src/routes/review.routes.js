const router = require('express').Router();
const reviewController = require('../controllers/review.controller');
const { authenticate, authorize } = require('../middlewares/auth');
const { createReviewValidator, replyValidator, reviewListQueryValidator } = require('../validators/review.validator');
const validate = require('../middlewares/validate');
const { applyUuidParams } = require('../validators/uuid.validator');

// Geçersiz UUID -> 404 (Postgres uuid kolonunda 500'e düşmesin)
applyUuidParams(router, { id: 'Yorum bulunamadı', salonId: 'Salon bulunamadı' });

router.post('/', authenticate, createReviewValidator, validate, reviewController.create);
router.get('/my', authenticate, reviewListQueryValidator, validate, reviewController.getMyReviews);
router.get('/salon/:salonId', reviewListQueryValidator, validate, reviewController.getBySalon);
router.patch('/:id/reply', authenticate, authorize('SALON_OWNER'), replyValidator, validate, reviewController.reply);
router.patch('/:id/toggle-visibility', authenticate, authorize('ADMIN'), reviewController.toggleVisibility);

module.exports = router;
