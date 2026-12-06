const { body } = require('express-validator');

const serviceFields = ({ required }) => [
  body('categoryId').optional(!required).isUUID().withMessage('categoryId geçerli bir UUID olmalıdır'),
  body('name').optional(!required).isString().withMessage('name metin olmalıdır')
    .bail().trim().isLength({ min: 1, max: 255 }).withMessage('name 1-255 karakter olmalıdır'),
  body('description').optional({ values: 'null' }).isString().withMessage('description metin olmalıdır'),
  body('price').optional(!required).isNumeric().withMessage('price sayısal olmalıdır')
    .bail().isFloat({ min: 0 }).withMessage('price 0 veya daha büyük olmalıdır'),
  body('durationMinutes').optional(!required).isInt({ min: 1 }).withMessage('durationMinutes 1 veya daha büyük bir tam sayı olmalıdır'),
  body('imageUrl').optional({ values: 'null' }).isString().withMessage('imageUrl metin olmalıdır'),
  body('isActive').optional().isBoolean().withMessage('isActive true veya false olmalıdır'),
];

const createServiceValidator = serviceFields({ required: true });
const updateServiceValidator = serviceFields({ required: false });

module.exports = { createServiceValidator, updateServiceValidator };
