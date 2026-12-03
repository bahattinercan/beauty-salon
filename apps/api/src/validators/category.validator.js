const { body } = require('express-validator');

// #18 — `isActive` katı boolean'a çevrilir. `Boolean()` kullanıldığında "false"
// string'i true olduğu için kategori pasifleştirilemiyordu (200 dönüyor, kayıt
// aktif kalıyordu). Burada yalnız bilinen gösterimler kabul edilir, gerisi 400.
const STRICT_BOOLEAN_VALUES = new Map([
  [true, true],
  ['true', true],
  [1, true],
  ['1', true],
  [false, false],
  ['false', false],
  [0, false],
  ['0', false],
]);

const toStrictBoolean = (value) => (
  STRICT_BOOLEAN_VALUES.has(value) ? STRICT_BOOLEAN_VALUES.get(value) : value
);

// Ortak gövde alanları: create ve update aynı kuralları paylaşır.
const categoryFields = ({ required }) => [
  body('name')
    .optional(!required)
    .trim()
    .isLength({ min: 2, max: 100 })
    .withMessage('name 2-100 karakter olmalıdır'),
  body('iconName')
    .optional(!required)
    .trim()
    .isLength({ min: 1, max: 100 })
    .withMessage('iconName 1-100 karakter olmalıdır'),
  // Sanitizer önce çalışır: "abc" -> NaN, ardından isInt() 400 ile alanı adlandırır
  // (INTEGER kolona giden geçersiz değer eskiden 500 üretiyordu).
  body('sortOrder')
    .optional()
    .toInt()
    .isInt({ min: 0 })
    .withMessage('sortOrder 0 veya daha büyük bir tam sayı olmalıdır'),
  body('isActive')
    .optional()
    .customSanitizer(toStrictBoolean)
    .isBoolean()
    .withMessage('isActive true veya false olmalıdır'),
  body('description')
    .optional({ values: 'null' })
    .isLength({ max: 1000 })
    .withMessage('description en fazla 1000 karakter olabilir'),
  body('imageUrl')
    .optional({ values: 'null' })
    .isString()
    .withMessage('imageUrl metin olmalıdır')
    .isLength({ max: 500 })
    .withMessage('imageUrl en fazla 500 karakter olabilir'),
  body('videoUrl')
    .optional({ values: 'null' })
    .isString()
    .withMessage('videoUrl metin olmalıdır')
    .isLength({ max: 500 })
    .withMessage('videoUrl en fazla 500 karakter olabilir'),
];

const createCategoryValidator = categoryFields({ required: true });

const updateCategoryValidator = categoryFields({ required: false });

module.exports = { createCategoryValidator, updateCategoryValidator, toStrictBoolean };
