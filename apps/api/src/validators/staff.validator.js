const { body } = require('express-validator');
const { UUID_PATTERN } = require('./uuid.validator');

const staffFields = ({ required }) => [
  body('fullName').optional(!required).isString().withMessage('fullName metin olmalıdır')
    .bail().trim().isLength({ min: 1, max: 255 }).withMessage('fullName 1-255 karakter olmalıdır'),
  body('title').optional(!required).isString().withMessage('title metin olmalıdır')
    .bail().trim().isLength({ min: 1, max: 255 }).withMessage('title 1-255 karakter olmalıdır'),
  body('bio').optional({ values: 'null' }).isString().withMessage('bio metin olmalıdır'),
  body('avatarUrl').optional({ values: 'null' }).isString().withMessage('avatarUrl metin olmalıdır'),
  body('isActive').optional().isBoolean().withMessage('isActive true veya false olmalıdır'),
  body('serviceIds').optional().isArray().withMessage('serviceIds bir dizi olmalıdır')
    .bail().custom(ids => ids.every(id => typeof id === 'string' && UUID_PATTERN.test(id)))
    .withMessage('serviceIds geçerli UUID değerleri içermelidir'),
];

const createStaffValidator = staffFields({ required: true });
const updateStaffValidator = staffFields({ required: false });

module.exports = { createStaffValidator, updateStaffValidator };
