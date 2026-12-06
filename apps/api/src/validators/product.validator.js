const { body } = require('express-validator');

const productFields = ({ required }) => [
  body('name').optional(!required).isString().withMessage('name metin olmalıdır')
    .bail().trim().isLength({ min: 1, max: 200 }).withMessage('name 1-200 karakter olmalıdır'),
  body('description').optional({ values: 'null' }).isString().withMessage('description metin olmalıdır')
    .bail().isLength({ max: 2000 }).withMessage('description en fazla 2000 karakter olabilir'),
  body('price').optional(!required).isNumeric().withMessage('price sayısal olmalıdır')
    .bail().isFloat({ min: 0 }).withMessage('price: Fiyat 0 veya daha büyük olmalıdır'),
  body('stockQuantity').optional().isInt({ min: 0 }).withMessage('stockQuantity: Stok miktarı 0 veya daha büyük olmalıdır'),
  body('category').optional({ values: 'null' }).isString().withMessage('category metin olmalıdır')
    .bail().isLength({ max: 100 }).withMessage('category en fazla 100 karakter olabilir'),
  body('images').optional().isArray().withMessage('images bir dizi olmalıdır'),
  body('isActive').optional().isBoolean().withMessage('isActive true veya false olmalıdır'),
];

const createProductValidator = productFields({ required: true });
const updateProductValidator = productFields({ required: false });

module.exports = { createProductValidator, updateProductValidator };
