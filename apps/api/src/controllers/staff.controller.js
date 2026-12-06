const { Staff, Service, Salon, StaffService, ServiceCategory } = require('../models');
const { successResponse } = require('../utils/helpers');
const { pickWritableFields } = require('../utils/writableFields');

// Gövdeyle yazılabilen çalışan kolonları (#14). salonId create'te req.params'tan gelir,
// PATCH'te hiç yazılmaz; serviceIds ilişki tablosu için ayrı ele alınır.
const STAFF_WRITE_FIELDS = ['fullName', 'title', 'bio', 'avatarUrl', 'isActive'];

// GET /salons/:salonId/staff
// #15: ?includeInactive=true pasif çalışanları da döndürür ve yalnız salon sahibine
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

    const staff = await Staff.findAll({
      where,
      include: [{
        model: Service, as: 'services',
        through: { attributes: [] },
        include: [{ model: ServiceCategory, as: 'category' }],
      }],
      order: [['fullName', 'ASC']],
    });
    successResponse(res, staff);
  } catch (error) {
    next(error);
  }
};

// POST /salons/:salonId/staff
const create = async (req, res, next) => {
  try {
    // Salon sahipliği kontrolü
    const salon = await Salon.findByPk(req.params.salonId);
    if (!salon) return res.status(404).json({ success: false, message: 'Salon bulunamadı' });
    if (req.user.role !== 'ADMIN' && salon.ownerId !== req.user.id) {
      return res.status(403).json({ success: false, message: 'Bu salon üzerinde yetkiniz yok' });
    }

    const { serviceIds } = req.body;
    const payload = pickWritableFields(req.body, STAFF_WRITE_FIELDS);
    const staff = await Staff.create({ ...payload, salonId: req.params.salonId });

    if (serviceIds && serviceIds.length > 0) {
      const records = serviceIds.map(serviceId => ({ staffId: staff.id, serviceId }));
      await StaffService.bulkCreate(records, { ignoreDuplicates: true });
    }

    const result = await Staff.findByPk(staff.id, {
      include: [{ model: Service, as: 'services', through: { attributes: [] } }],
    });
    successResponse(res, result, 201);
  } catch (error) {
    next(error);
  }
};

// PATCH /staff/:id
const update = async (req, res, next) => {
  try {
    const staff = await Staff.findByPk(req.params.id, { include: [{ model: Salon, as: 'salon' }] });
    if (!staff) {
      return res.status(404).json({ success: false, message: 'Çalışan bulunamadı' });
    }
    if (req.user.role !== 'ADMIN' && staff.salon.ownerId !== req.user.id) {
      return res.status(403).json({ success: false, message: 'Yetkiniz yok' });
    }

    const { serviceIds } = req.body;
    await staff.update(pickWritableFields(req.body, STAFF_WRITE_FIELDS));

    if (serviceIds !== undefined) {
      await StaffService.destroy({ where: { staffId: staff.id } });
      if (serviceIds.length > 0) {
        const records = serviceIds.map(serviceId => ({ staffId: staff.id, serviceId }));
        await StaffService.bulkCreate(records, { ignoreDuplicates: true });
      }
    }

    const result = await Staff.findByPk(staff.id, {
      include: [{ model: Service, as: 'services', through: { attributes: [] } }],
    });
    successResponse(res, result);
  } catch (error) {
    next(error);
  }
};

// DELETE /staff/:id (soft delete)
const remove = async (req, res, next) => {
  try {
    const staff = await Staff.findByPk(req.params.id, { include: [{ model: Salon, as: 'salon' }] });
    if (!staff) {
      return res.status(404).json({ success: false, message: 'Çalışan bulunamadı' });
    }
    if (req.user.role !== 'ADMIN' && staff.salon.ownerId !== req.user.id) {
      return res.status(403).json({ success: false, message: 'Yetkiniz yok' });
    }

    await staff.update({ isActive: false });
    successResponse(res, { message: 'Çalışan devre dışı bırakıldı' });
  } catch (error) {
    next(error);
  }
};

module.exports = { getBySalon, create, update, remove };
