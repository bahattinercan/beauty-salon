const { Service, ServiceCategory, Salon, Staff } = require('../models');
const { successResponse } = require('../utils/helpers');
const { pickWritableFields, numericFieldErrors } = require('../utils/writableFields');

// Gövdeyle yazılabilen hizmet kolonları (#14). salonId her zaman req.params'tan
// gelir; gövde bir hizmeti başka salona taşıyamaz.
const SERVICE_WRITE_FIELDS = [
  'categoryId', 'name', 'description', 'price', 'durationMinutes', 'imageUrl', 'isActive',
];

// Bu uçlarda rota seviyesinde validator yok; sayısal alanlar denetleyicide
// doğrulanır ki hatalı gövde 500 yerine alan bazlı 400 dönsün (#14).
const SERVICE_NUMERIC_FIELDS = {
  price: 'Fiyat sayısal olmalıdır',
  durationMinutes: 'Süre sayısal olmalıdır',
};

// GET /services/:id
const getById = async (req, res, next) => {
  try {
    const service = await Service.findByPk(req.params.id, {
      include: [{ model: ServiceCategory, as: 'category' }],
    });
    if (!service) return res.status(404).json({ success: false, message: 'Hizmet bulunamadı' });
    successResponse(res, service);
  } catch (error) {
    next(error);
  }
};

// GET /salons/:salonId/services
// #15: ?includeInactive=true pasif hizmetleri de döndürür ve yalnız salon sahibine
// açıktır (yazma uçlarındaki aynı sahiplik kontrolü). Bayraksız istek bugünkü gibi
// yalnız aktifleri döner; gövde biçimi değişmez.
const getBySalon = async (req, res, next) => {
  try {
    const includeInactive = req.query.includeInactive === 'true';
    if (includeInactive) {
      const salon = await Salon.findByPk(req.params.salonId);
      if (!salon) {
        return res.status(404).json({ success: false, message: 'Salon bulunamadı' });
      }
      if (!req.user || (req.user.role !== 'ADMIN' && salon.ownerId !== req.user.id)) {
        return res.status(403).json({ success: false, message: 'Bu salon üzerinde yetkiniz yok' });
      }
    }

    const where = { salonId: req.params.salonId };
    if (!includeInactive) where.isActive = true;

    const services = await Service.findAll({
      where,
      include: [{ model: ServiceCategory, as: 'category' }],
      order: [[{ model: ServiceCategory, as: 'category' }, 'sortOrder', 'ASC'], ['name', 'ASC']],
    });
    successResponse(res, services);
  } catch (error) {
    next(error);
  }
};

// POST /salons/:salonId/services
const create = async (req, res, next) => {
  try {
    const salon = await Salon.findByPk(req.params.salonId);
    if (!salon) return res.status(404).json({ success: false, message: 'Salon bulunamadı' });
    if (req.user.role !== 'ADMIN' && salon.ownerId !== req.user.id) {
      return res.status(403).json({ success: false, message: 'Bu salon üzerinde yetkiniz yok' });
    }

    const payload = pickWritableFields(req.body, SERVICE_WRITE_FIELDS);
    const numericErrors = numericFieldErrors(payload, SERVICE_NUMERIC_FIELDS);
    if (numericErrors.length > 0) {
      return res.status(400).json({ success: false, message: 'Doğrulama hatası', errors: numericErrors });
    }

    const service = await Service.create({ ...payload, salonId: req.params.salonId });
    const result = await Service.findByPk(service.id, {
      include: [{ model: ServiceCategory, as: 'category' }],
    });
    successResponse(res, result, 201);
  } catch (error) {
    next(error);
  }
};

// PATCH /services/:id
const update = async (req, res, next) => {
  try {
    const service = await Service.findByPk(req.params.id, {
      include: [{ model: Salon, as: 'salon' }],
    });
    if (!service) return res.status(404).json({ success: false, message: 'Hizmet bulunamadı' });
    if (req.user.role !== 'ADMIN' && service.salon.ownerId !== req.user.id) {
      return res.status(403).json({ success: false, message: 'Yetkiniz yok' });
    }

    const payload = pickWritableFields(req.body, SERVICE_WRITE_FIELDS);
    const numericErrors = numericFieldErrors(payload, SERVICE_NUMERIC_FIELDS);
    if (numericErrors.length > 0) {
      return res.status(400).json({ success: false, message: 'Doğrulama hatası', errors: numericErrors });
    }

    await service.update(payload);
    const updated = await Service.findByPk(service.id, {
      include: [{ model: ServiceCategory, as: 'category' }],
    });
    successResponse(res, updated);
  } catch (error) {
    next(error);
  }
};

// DELETE /services/:id (soft delete)
const remove = async (req, res, next) => {
  try {
    const service = await Service.findByPk(req.params.id, {
      include: [{ model: Salon, as: 'salon' }],
    });
    if (!service) return res.status(404).json({ success: false, message: 'Hizmet bulunamadı' });
    if (req.user.role !== 'ADMIN' && service.salon.ownerId !== req.user.id) {
      return res.status(403).json({ success: false, message: 'Yetkiniz yok' });
    }

    await service.update({ isActive: false });
    successResponse(res, { message: 'Hizmet devre dışı bırakıldı' });
  } catch (error) {
    next(error);
  }
};

module.exports = { getBySalon, getById, create, update, remove };
