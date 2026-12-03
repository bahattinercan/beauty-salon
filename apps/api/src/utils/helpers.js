const { parsePagination, paginationMeta } = require('./pagination');

// Haversine mesafe hesaplama (km)
const calculateDistance = (lat1, lon1, lat2, lon2) => {
  const R = 6371;
  const dLat = toRad(lat2 - lat1);
  const dLon = toRad(lon2 - lon1);
  const a =
    Math.sin(dLat / 2) * Math.sin(dLat / 2) +
    Math.cos(toRad(lat1)) * Math.cos(toRad(lat2)) *
    Math.sin(dLon / 2) * Math.sin(dLon / 2);
  const c = 2 * Math.atan2(Math.sqrt(a), Math.sqrt(1 - a));
  return Math.round(R * c * 100) / 100;
};

const toRad = (deg) => deg * (Math.PI / 180);

// Sayfalama helper — #17: tek kaynak `utils/pagination.js`.
// Değişmez: geçersiz `page`/`limit` varsayılana düşer, `limit` 100'de kırpılır;
// böylece NaN hiçbir zaman Sequelize sorgusuna ulaşmaz.
const paginate = (page = 1, limit = 20) => parsePagination(page, limit);

// Sayfalama response — iç içe zarf (`data` + `meta`), eski sözleşmeyi korur
const paginatedResponse = (data, total, page, limit) => ({
  data,
  meta: paginationMeta(total, page, limit),
});

// Başarılı response — `meta` verilirse `data`nın yanına eklenir (mevcut alanlar korunur)
const successResponse = (res, data, statusCode = 200, meta) => {
  res.status(statusCode).json({
    success: true,
    data,
    ...(meta ? { meta } : {}),
    timestamp: new Date().toISOString(),
  });
};

module.exports = {
  calculateDistance,
  paginate,
  paginatedResponse,
  paginationMeta,
  successResponse,
};
