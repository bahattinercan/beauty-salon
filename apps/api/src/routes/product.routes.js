const router = require('express').Router();
const productController = require('../controllers/product.controller');
const { authenticate, authorize } = require('../middlewares/auth');
const { updateProductValidator } = require('../validators/product.validator');
const validate = require('../middlewares/validate');
const { applyUuidParams } = require('../validators/uuid.validator');

// Geçersiz UUID -> 404 (Postgres uuid kolonunda 500'e düşmesin)
applyUuidParams(router, { id: 'Ürün bulunamadı' });

// Ürün güncelle (salon sahibi) — before /:id
router.patch('/:id', authenticate, authorize('SALON_OWNER', 'ADMIN'), updateProductValidator, validate, productController.update);

// Ürün sil / devre dışı bırak (salon sahibi) — before /:id
router.delete('/:id', authenticate, authorize('SALON_OWNER', 'ADMIN'), productController.remove);

// Tekil ürün getir (public)
router.get('/:id', productController.getById);

module.exports = router;
