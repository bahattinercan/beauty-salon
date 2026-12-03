const { query } = require('express-validator');

// #17 — Sayfalama sözleşmesi tek yerde: `page`/`limit` ayrıştırma, varsayılan,
// üst sınır ve doğrulama kuralları. Liste uçları bu modülü kullanır.
//
// Neden gerekliydi: `paginate()` içinde `Math.max(1, parseInt('abc'))` = NaN
// olduğu için `?limit=abc` NaN'ı Sequelize'e taşıyıp 500 üretiyordu. Burada
// çözülemeyen değer varsayılana düşer, router'larda ise `paginationRules` +
// `validate` 400 + alan mesajı döner (500 değil).
const DEFAULT_PAGE = 1;
const DEFAULT_LIMIT = 20;
const MAX_LIMIT = 100;

const toPositiveInt = (value) => {
  if (value === undefined || value === null || value === '') return null;
  const parsed = Number.parseInt(value, 10);
  return Number.isFinite(parsed) && parsed >= 1 ? parsed : null;
};

/**
 * `page`/`limit` query değerlerini güvenli sayfalama parametrelerine çevirir.
 * Geçersiz veya eksik değer varsayılana düşer, `limit` MAX_LIMIT'te kırpılır;
 * dönen `offset`/`limit` her zaman sonlu tam sayıdır.
 */
const parsePagination = (page, limit) => {
  const resolvedPage = toPositiveInt(page) ?? DEFAULT_PAGE;
  const resolvedLimit = Math.min(MAX_LIMIT, toPositiveInt(limit) ?? DEFAULT_LIMIT);
  return { page: resolvedPage, limit: resolvedLimit, offset: (resolvedPage - 1) * resolvedLimit };
};

// Liste yanıtlarının `meta` bloğu: mevcut `data` alanı korunur, sayaçlar eklenir.
const paginationMeta = (total, page, limit) => ({
  total,
  page,
  limit,
  totalPages: Math.ceil(total / limit),
});

// Router'larda `validate` ile birlikte kullanılan ortak kurallar.
const paginationRules = [
  query('page').optional().isInt({ min: 1 })
    .withMessage('page 1 veya daha büyük bir tam sayı olmalıdır'),
  // limit üst sınırı hata değil: 100'ün üzeri parsePagination içinde kırpılır
  query('limit').optional().isInt({ min: 1 })
    .withMessage('limit 1 veya daha büyük bir tam sayı olmalıdır'),
];

module.exports = {
  parsePagination,
  paginationMeta,
  paginationRules,
  DEFAULT_PAGE,
  DEFAULT_LIMIT,
  MAX_LIMIT,
};
