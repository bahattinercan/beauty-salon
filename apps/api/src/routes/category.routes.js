const router = require('express').Router();
const categoryController = require('../controllers/category.controller');
const { authenticate, authorize } = require('../middlewares/auth');
const { createCategoryValidator, updateCategoryValidator } = require('../validators/category.validator');
const validate = require('../middlewares/validate');
const { applyUuidParams } = require('../validators/uuid.validator');

// Geçersiz UUID -> 404 (Postgres uuid kolonunda 500'e düşmesin)
applyUuidParams(router, { id: 'Kategori bulunamadı' });

// GET /categories — Tüm kategorileri getir (public)
router.get('/', categoryController.getCategories);

// POST /categories — Yeni kategori oluştur (Admin)
router.post('/', authenticate, authorize('ADMIN'), createCategoryValidator, validate, categoryController.createCategory);

// PATCH /categories/:id — Kategori güncelle (Admin)
router.patch('/:id', authenticate, authorize('ADMIN'), updateCategoryValidator, validate, categoryController.updateCategory);

// DELETE /categories/:id — Kategori sil (Admin)
router.delete('/:id', authenticate, authorize('ADMIN'), categoryController.deleteCategory);

module.exports = router;
