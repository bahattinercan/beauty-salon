const { Op, fn, col } = require('sequelize');
const { sequelize } = require('../config/database');
const { Appointment, AppointmentService, Service, Staff, Salon, StaffService, User } = require('../models');
const { successResponse, paginate, paginationMeta } = require('../utils/helpers');
const { serializeAppointment, appointmentItemsInclude } = require('../utils/appointmentSerializer');
const { NOTIFICATION_EVENTS, notifySalonOwner, notifyUser } = require('../utils/notificationEvents');

const MAX_SERVICES_PER_APPOINTMENT = 5;

// Gövde `serviceIds: []` (çoklu) veya `serviceId` (tek, geriye dönük) kabul eder.
// Sorgu parametresinde `serviceIds=a,b` biçimi de desteklenir.
const resolveServiceIds = (payload) => {
  const rawValues = [];
  const push = (value) => {
    if (value === null || value === undefined || value === '') return;
    if (Array.isArray(value)) {
      value.forEach(push);
      return;
    }
    if (typeof value === 'string' && value.includes(',')) {
      value.split(',').forEach(push);
      return;
    }
    rawValues.push(String(value));
  };

  push(payload.serviceIds);
  push(payload.serviceId);
  return [...new Set(rawValues)];
};

const toMinutes = (time) => {
  const [hours, minutes] = String(time).split(':').map(Number);
  return hours * 60 + minutes;
};

const toHHmm = (totalMinutes) => {
  const hours = Math.floor(totalMinutes / 60);
  const minutes = totalMinutes % 60;
  return `${String(hours).padStart(2, '0')}:${String(minutes).padStart(2, '0')}`;
};

/**
 * Seçilen hizmetlerin TAMAMINI sunan, salona ait ve aktif çalışanlar.
 * Çoklu hizmette tek randevu tek personelde yürüdüğü için kesişim alınır.
 */
const staffServingAllServices = async (serviceIds, salonId) => {
  const links = await StaffService.findAll({ where: { serviceId: { [Op.in]: serviceIds } } });
  const perService = serviceIds.map(
    (id) => new Set(links.filter((link) => link.serviceId === id).map((link) => link.staffId))
  );
  const candidates = [...(perService[0] ?? [])].filter((staffId) =>
    perService.every((set) => set.has(staffId))
  );
  if (candidates.length === 0) return [];

  return Staff.findAll({
    where: { id: { [Op.in]: candidates }, salonId, isActive: true },
    order: [['fullName', 'ASC']],
  });
};

const appointmentIncludes = () => [
  { model: Salon, as: 'salon', attributes: ['id', 'name', 'phone'] },
  { model: Staff, as: 'staff', attributes: ['id', 'fullName'] },
  appointmentItemsInclude,
];

// POST /appointments
const create = async (req, res, next) => {
  try {
    const { salonId, staffId, date, startTime, note } = req.body;
    const serviceIds = resolveServiceIds(req.body);

    if (serviceIds.length === 0) {
      return res.status(400).json({ success: false, message: 'En az bir hizmet seçmelisiniz' });
    }
    if (serviceIds.length > MAX_SERVICES_PER_APPOINTMENT) {
      return res.status(400).json({
        success: false,
        message: `Bir randevuda en fazla ${MAX_SERVICES_PER_APPOINTMENT} hizmet seçilebilir`,
      });
    }

    // 1. Hizmet kontrolü — seçim sırası korunur (ilk hizmet ana hizmet olur)
    const found = await Service.findAll({ where: { id: { [Op.in]: serviceIds } } });
    if (found.length !== serviceIds.length) {
      return res.status(404).json({ success: false, message: 'Hizmet bulunamadı' });
    }
    const services = serviceIds.map((id) => found.find((service) => service.id === id));
    if (services.some((service) => !service || !service.isActive)) {
      return res.status(404).json({ success: false, message: 'Hizmet bulunamadı' });
    }

    // 2. Geçmiş tarih kontrolü
    const today = new Date();
    today.setHours(0, 0, 0, 0);
    if (new Date(date) < today) {
      return res.status(400).json({ success: false, message: 'Geçmiş bir tarihe randevu alınamaz' });
    }

    // 3. Toplam süre ve bitiş saati (hizmetler sırayla yapılır)
    const totalDurationMinutes = services.reduce((sum, service) => sum + service.durationMinutes, 0);
    const totalPrice = services.reduce((sum, service) => sum + Number(service.price || 0), 0);
    const startMinutes = toMinutes(startTime);
    const totalMinutes = startMinutes + totalDurationMinutes;
    const endTime = toHHmm(totalMinutes);

    // 4. Salon çalışma saatleri kontrolü
    const salon = await Salon.findByPk(salonId);
    if (!salon || !salon.isActive || !salon.isVerified) {
      return res.status(404).json({ success: false, message: 'Salon bulunamadı veya aktif değil' });
    }

    // #2 — salon adına randevu: `customerId` yalnızca salon sahibinin KENDİ salonu
    // için ve yalnızca o salonda randevu geçmişi olan bir müşteri için kullanılır.
    // Geçersiz müşteri kendi kendine randevuya düşmez: sessiz geri dönüş yok.
    // `customerId` yoksa davranış eskisi gibi kalır (customerId = req.user.id).
    const requestedCustomerId = req.body.customerId || null;
    if (requestedCustomerId) {
      if (req.user.role !== 'SALON_OWNER') {
        return res.status(403).json({
          success: false,
          message: 'Yalnızca salon sahibi müşteri adına randevu oluşturabilir',
        });
      }
      if (salon.ownerId !== req.user.id) {
        return res.status(403).json({
          success: false,
          message: 'Yalnızca kendi salonunuz adına randevu oluşturabilirsiniz',
        });
      }
      const knownCustomer = await Appointment.findOne({
        where: { salonId: salon.id, customerId: requestedCustomerId },
        attributes: ['id'],
      });
      if (!knownCustomer) {
        return res.status(400).json({
          success: false,
          message: 'Seçilen müşterinin bu salonda randevu geçmişi yok',
        });
      }
    }
    const bookedCustomerId = requestedCustomerId || req.user.id;

    const dayNames = ['sunday', 'monday', 'tuesday', 'wednesday', 'thursday', 'friday', 'saturday'];
    const dayOfWeek = dayNames[new Date(date).getDay()];
    const daySchedule = salon.workingHours?.[dayOfWeek];

    // Salon uyumu: tüm hizmetler ve (varsa) personel randevunun salonuna ait olmalı (#7)
    if (services.some((service) => service.salonId !== salon.id)) {
      return res.status(400).json({ success: false, message: 'Seçilen hizmetlerden biri bu salona ait değil' });
    }
    if (staffId) {
      const staff = await Staff.findByPk(staffId, { attributes: ['id', 'salonId'] });
      if (!staff || staff.salonId !== salon.id) {
        return res.status(400).json({ success: false, message: 'Seçilen çalışan bu salona ait değil' });
      }
    }

    // workingHours'ta tanımlı olmayan gün "kapalı gün"dür: kontrol atlanmaz (#9)
    if (!daySchedule || !daySchedule.open || !daySchedule.close) {
      return res.status(400).json({ success: false, message: 'Salon seçilen gün kapalı, randevu alınamaz' });
    }

    const [openH, openM] = daySchedule.open.split(':').map(Number);
    const [closeH, closeM] = daySchedule.close.split(':').map(Number);
    const openMin = openH * 60 + openM;
    const closeMin = closeH * 60 + closeM;

    if (startMinutes < openMin || totalMinutes > closeMin) {
      return res.status(400).json({ success: false, message: 'Seçilen saat, salonun çalışma saatleri dışında' });
    }

    // 5. Çalışan seçimi
    //    staffId verilmediyse ("herhangi bir çalışan") TÜM hizmetleri sunan,
    //    salona ait ve seçilen saatte boş olan ilk çalışan atanır.
    const candidates = await staffServingAllServices(serviceIds, salonId);

    if (staffId && !candidates.some((candidate) => candidate.id === staffId)) {
      return res.status(400).json({ success: false, message: 'Bu çalışan seçilen hizmetlerin tamamını sunmuyor' });
    }

    const isFree = async (candidateId) => {
      const conflicting = await Appointment.findOne({
        where: {
          staffId: candidateId,
          date,
          status: { [Op.in]: ['PENDING', 'CONFIRMED'] },
          [Op.or]: [
            { startTime: { [Op.lt]: endTime }, endTime: { [Op.gt]: startTime } },
          ],
        },
      });
      return !conflicting;
    };

    let resolvedStaffId = staffId;
    if (!resolvedStaffId) {
      for (const candidate of candidates) {
        if (await isFree(candidate.id)) {
          resolvedStaffId = candidate.id;
          break;
        }
      }
      if (!resolvedStaffId) {
        return res.status(409).json({
          success: false,
          message: 'Seçilen hizmetlerin tamamını sunan hiçbir çalışan bu saatte boş değil',
        });
      }
    } else if (!(await isFree(resolvedStaffId))) {
      return res.status(409).json({ success: false, message: 'Seçilen saatte çalışanın başka bir randevusu var (saat çakışması)' });
    }

    // 6. Randevu + hizmet satırları tek transaction'da
    const appointmentId = await sequelize.transaction(async (transaction) => {
      const appointment = await Appointment.create({
        customerId: bookedCustomerId,
        salonId,
        staffId: resolvedStaffId,
        serviceId: services[0].id,
        totalPrice,
        totalDurationMinutes,
        date,
        startTime,
        endTime,
        note,
      }, { transaction });

      await AppointmentService.bulkCreate(
        services.map((service, index) => ({
          appointmentId: appointment.id,
          serviceId: service.id,
          price: service.price,
          durationMinutes: service.durationMinutes,
          position: index,
        })),
        { transaction }
      );

      return appointment.id;
    });

    const result = await Appointment.findByPk(appointmentId, { include: appointmentIncludes() });

    // #4 — yeni randevu olayı: salon sahibine tek bildirim yazılır.
    // Ad, randevunun müşterisinden gelir (salon adına kayıtta müşteri, sahip değil).
    const customer = await User.findByPk(bookedCustomerId, { attributes: ['fullName'] });
    const customerName = customer ? customer.fullName : '';
    await notifySalonOwner({
      salon,
      actorId: req.user.id,
      event: NOTIFICATION_EVENTS.APPOINTMENT_CREATED,
      eventId: appointmentId,
      title: 'Yeni randevu',
      body: `${customerName} ${date} ${startTime} için randevu oluşturdu`,
      data: {
        appointmentId,
        customerName,
        date,
        startTime,
        endTime,
        serviceNames: services.map((service) => service.name),
      },
    });

    successResponse(res, serializeAppointment(result), 201);
  } catch (error) {
    next(error);
  }
};


// GET /appointments/available-slots
const getAvailableSlots = async (req, res, next) => {
  try {
    const { salonId, staffId, date } = req.query;
    const serviceIds = resolveServiceIds(req.query);

    if (serviceIds.length === 0) {
      return res.status(400).json({ success: false, message: 'En az bir hizmet seçmelisiniz' });
    }
    if (serviceIds.length > MAX_SERVICES_PER_APPOINTMENT) {
      return res.status(400).json({
        success: false,
        message: `Bir randevuda en fazla ${MAX_SERVICES_PER_APPOINTMENT} hizmet seçilebilir`,
      });
    }

    const found = await Service.findAll({ where: { id: { [Op.in]: serviceIds } } });
    if (found.length !== serviceIds.length) {
      return res.status(404).json({ success: false, message: 'Hizmet bulunamadı' });
    }
    // Slot uzunluğu seçilen hizmetlerin toplam süresidir (tek randevuda sırayla)
    const totalDurationMinutes = found.reduce((sum, service) => sum + service.durationMinutes, 0);

    const salon = await Salon.findByPk(salonId);
    if (!salon) return res.status(404).json({ success: false, message: 'Salon bulunamadı' });

    const dayNames = ['sunday', 'monday', 'tuesday', 'wednesday', 'thursday', 'friday', 'saturday'];
    const dayOfWeek = dayNames[new Date(date).getDay()];
    const daySchedule = salon.workingHours?.[dayOfWeek];

    if (!daySchedule || !daySchedule.open) {
      return successResponse(res, []);
    }

    const [openH, openM] = daySchedule.open.split(':').map(Number);
    const [closeH, closeM] = daySchedule.close.split(':').map(Number);
    const openMin = openH * 60 + openM;
    const closeMin = closeH * 60 + closeM;

    // Personel havuzu: yalnız tüm hizmetleri sunan çalışanlar. staffId verilirse
    // havuz o çalışana indirgenir; hizmetlerin tamamını sunmuyorsa slot dönmez.
    const capableStaff = await staffServingAllServices(serviceIds, salon.id);
    const staffPool = staffId
      ? capableStaff.filter((member) => member.id === staffId).map((member) => member.id)
      : capableStaff.map((member) => member.id);
    if (!staffPool.length) return successResponse(res, []);

    // Mevcut randevular (yalnız ilgili personel)
    const existing = await Appointment.findAll({
      where: {
        staffId: { [Op.in]: staffPool },
        date,
        status: { [Op.in]: ['PENDING', 'CONFIRMED'] },
      },
      order: [['startTime', 'ASC']],
    });

    const busyByStaff = new Map(staffPool.map((id) => [id, []]));
    existing.forEach((apt) => {
      if (busyByStaff.has(apt.staffId)) busyByStaff.get(apt.staffId).push(apt);
    });

    const isStaffFree = (id, slotStart, slotEnd) => !busyByStaff
      .get(id)
      .some((apt) => slotStart < toMinutes(apt.endTime) && slotEnd > toMinutes(apt.startTime));

    // Slot üret
    const slots = [];
    const interval = 30;

    for (let min = openMin; min + totalDurationMinutes <= closeMin; min += interval) {
      const h = Math.floor(min / 60);
      const m = min % 60;
      const timeStr = `${String(h).padStart(2, '0')}:${String(m).padStart(2, '0')}`;
      const slotEnd = min + totalDurationMinutes;

      const available = staffPool.some((id) => isStaffFree(id, min, slotEnd));

      slots.push({ time: timeStr, available });
    }

    successResponse(res, slots);
  } catch (error) {
    next(error);
  }
};

// GET /appointments/my — sayfalı (#17). `data` dizi kalır, sayfa bilgisi `meta`ya eklenir.
const getMyAppointments = async (req, res, next) => {
  try {
    const { page, limit, offset } = paginate(req.query.page, req.query.limit);
    const where = { customerId: req.user.id };
    if (req.query.status) where.status = req.query.status;

    const { count, rows } = await Appointment.findAndCountAll({
      where,
      include: [
        { model: Salon, as: 'salon', attributes: ['id', 'name', 'logoUrl', 'address', 'phone'] },
        { model: Staff, as: 'staff', attributes: ['id', 'fullName', 'avatarUrl'] },
        appointmentItemsInclude,
      ],
      order: [['date', 'DESC'], ['startTime', 'DESC']],
      limit,
      offset,
      distinct: true,
    });

    successResponse(res, rows.map(serializeAppointment), 200, paginationMeta(count, page, limit));
  } catch (error) {
    next(error);
  }
};

// GET /appointments/salon/:salonId
const getSalonAppointments = async (req, res, next) => {
  try {
    const { page, limit, offset } = paginate(req.query.page, req.query.limit);
    // Sahiplik kontrolü: SALON_OWNER yalnızca kendi salonunu okuyabilir, ADMIN her salonu okur
    const salon = await Salon.findByPk(req.params.salonId, { attributes: ['id', 'ownerId'] });
    if (!salon) {
      return res.status(404).json({ success: false, message: 'Salon bulunamadı' });
    }

    if (req.user.role === 'SALON_OWNER' && salon.ownerId !== req.user.id) {
      return res.status(403).json({ success: false, message: 'Bu salonun randevularını görüntüleme yetkiniz yok' });
    }

    const where = { salonId: salon.id };
    // Tek istekte tarih aralığı verilebilir (dashboard N+1'i için): ?from=YYYY-MM-DD&to=YYYY-MM-DD
    if (req.query.from && req.query.to) {
      where.date = { [Op.between]: [req.query.from, req.query.to] };
    } else if (req.query.date) {
      where.date = req.query.date;
    }
    if (req.query.status) where.status = req.query.status;

    const { count, rows } = await Appointment.findAndCountAll({
      where,
      include: [
        { model: User, as: 'customer', attributes: ['id', 'fullName', 'phone', 'avatarUrl'] },
        { model: Staff, as: 'staff', attributes: ['id', 'fullName'] },
        appointmentItemsInclude,
      ],
      order: [['date', 'ASC'], ['startTime', 'ASC']],
      limit,
      offset,
      distinct: true,
    });

    successResponse(res, rows.map(serializeAppointment), 200, paginationMeta(count, page, limit));
  } catch (error) {
    next(error);
  }
};

// GET /salons/:salonId/customers — salonun müşterileri (#2).
//
// Ayrı bir müşteri tablosu yok: liste salonun randevularından türetilir. Ziyaret
// geçmişi olan kullanıcılar tekilleştirilir, son ziyaret tarihine göre sıralanır
// ve `paginate`/`paginationMeta` sözleşmesiyle sayfalanır. Sahiplik kontrolü
// randevu listesiyle aynıdır: SALON_OWNER yalnız kendi salonunu okur, ADMIN her
// salonu okur.
const getSalonCustomers = async (req, res, next) => {
  try {
    const { page, limit, offset } = paginate(req.query.page, req.query.limit);

    const salon = await Salon.findByPk(req.params.salonId, { attributes: ['id', 'ownerId'] });
    if (!salon) {
      return res.status(404).json({ success: false, message: 'Salon bulunamadı' });
    }
    if (req.user.role === 'SALON_OWNER' && salon.ownerId !== req.user.id) {
      return res
        .status(403)
        .json({ success: false, message: 'Bu salonun müşterilerini görüntüleme yetkiniz yok' });
    }

    // Müşteri başına son ziyaret + randevu sayısı tek sorguda gelir
    const aggregates = await Appointment.findAll({
      where: { salonId: salon.id },
      attributes: [
        'customerId',
        [fn('MAX', col('date')), 'lastVisitDate'],
        [fn('COUNT', col('id')), 'appointmentCount'],
      ],
      group: ['customerId'],
      raw: true,
    });

    if (aggregates.length === 0) {
      return successResponse(res, [], 200, paginationMeta(0, page, limit));
    }

    const users = await User.findAll({
      where: { id: { [Op.in]: aggregates.map((row) => row.customerId) } },
      attributes: ['id', 'fullName', 'email', 'phone'],
    });
    const userById = new Map(users.map((user) => [user.id, user]));

    // DATEONLY kolonu raw sorguda string ya da Date dönebilir: tek biçime indir
    const asDateString = (value) => (value instanceof Date
      ? value.toISOString().split('T')[0]
      : String(value ?? '').split('T')[0]);

    const search = String(req.query.search || '').trim().toLocaleLowerCase('tr');

    const customers = aggregates
      .map((row) => {
        const user = userById.get(row.customerId);
        if (!user) return null;
        return {
          id: user.id,
          fullName: user.fullName,
          email: user.email || null,
          phone: user.phone || null,
          appointmentCount: Number(row.appointmentCount),
          lastVisitDate: asDateString(row.lastVisitDate),
        };
      })
      .filter(Boolean)
      .filter((customer) => !search
        || [customer.fullName, customer.email, customer.phone]
          .some((value) => String(value || '').toLocaleLowerCase('tr').includes(search)))
      .sort((a, b) => {
        if (a.lastVisitDate === b.lastVisitDate) return a.fullName.localeCompare(b.fullName);
        return a.lastVisitDate < b.lastVisitDate ? 1 : -1;
      });

    successResponse(
      res,
      customers.slice(offset, offset + limit),
      200,
      paginationMeta(customers.length, page, limit)
    );
  } catch (error) {
    next(error);
  }
};

// PATCH /appointments/:id/status (Salon owner)
const updateStatus = async (req, res, next) => {
  try {
    const appointment = await Appointment.findByPk(req.params.id, {
      include: [{ model: Salon, as: 'salon', attributes: ['id', 'name', 'ownerId'] }],
    });

    if (!appointment) {
      return res.status(404).json({ success: false, message: 'Randevu bulunamadı' });
    }

    if (req.user.role === 'SALON_OWNER' && appointment.salon.ownerId !== req.user.id) {
      return res.status(403).json({ success: false, message: 'Bu randevu üzerinde yetkiniz yok' });
    }

    // Terminal durum kontrolü — bu statülerden geçiş yapılamaz
    if (['COMPLETED', 'CANCELLED', 'NO_SHOW'].includes(appointment.status)) {
      return res.status(400).json({ success: false, message: 'Bu randevu üzerinde işlem yapılamaz' });
    }

    const validTransitions = {
      PENDING: ['CONFIRMED', 'CANCELLED'],
      CONFIRMED: ['COMPLETED', 'CANCELLED', 'NO_SHOW'],
    };

    const allowed = validTransitions[appointment.status] || [];
    if (!allowed.includes(req.body.status)) {
      return res.status(400).json({
        success: false,
        message: `${appointment.status} durumundan ${req.body.status} durumuna geçilemez`,
      });
    }

    if (req.body.status === 'COMPLETED') {
      const appointmentEnd = new Date(`${appointment.date}T${appointment.endTime}`);
      if (appointmentEnd > new Date()) {
        return res.status(400).json({
          success: false,
          message: 'Randevu saati henüz geçmedi, tamamlanamaz',
        });
      }
    }

    await appointment.update({ status: req.body.status });

    // #4 — iptal olayı. Salon sahibinin kendi işlemi bildirim üretmez
    // (alıcı = salon sahibi); müşteri/admin iptalinde sahibe tek bildirim.
    if (req.body.status === 'CANCELLED') {
      const customer = await User.findByPk(appointment.customerId, { attributes: ['fullName'] });
      const customerName = customer ? customer.fullName : '';
      await notifySalonOwner({
        salon: appointment.salon,
        actorId: req.user.id,
        event: NOTIFICATION_EVENTS.APPOINTMENT_CANCELLED,
        eventId: appointment.id,
        title: 'Randevu iptal edildi',
        body: `${customerName} ${appointment.date} ${appointment.startTime} randevusunu iptal etti`,
        data: {
          appointmentId: appointment.id,
          customerName,
          date: appointment.date,
          startTime: appointment.startTime,
        },
      });
    }

    // #17 — customer notification for status transitions (CONFIRMED, CANCELLED, COMPLETED, NO_SHOW).
    const salonName = appointment.salon ? appointment.salon.name : '';
    const customerEventConfig = {
      CONFIRMED: {
        event: NOTIFICATION_EVENTS.APPOINTMENT_CONFIRMED,
        title: 'Randevu onaylandı',
        body: `${salonName} ${appointment.date} ${appointment.startTime} randevunuzu onayladı`,
      },
      CANCELLED: {
        event: NOTIFICATION_EVENTS.APPOINTMENT_CANCELLED,
        title: 'Randevu iptal edildi',
        body: `${salonName} ${appointment.date} ${appointment.startTime} randevunuzu iptal etti`,
      },
      COMPLETED: {
        event: NOTIFICATION_EVENTS.APPOINTMENT_COMPLETED,
        title: 'Randevu tamamlandı',
        body: `${salonName} ${appointment.date} ${appointment.startTime} randevunuz tamamlandı`,
      },
      NO_SHOW: {
        event: NOTIFICATION_EVENTS.APPOINTMENT_NO_SHOW,
        title: 'Randevuya gelinmedi',
        body: `${salonName} ${appointment.date} ${appointment.startTime} randevunuz gelinmedi olarak işaretlendi`,
      },
    }[req.body.status];

    if (customerEventConfig) {
      await notifyUser({
        userId: appointment.customerId,
        actorId: req.user.id,
        event: customerEventConfig.event,
        eventId: appointment.id,
        title: customerEventConfig.title,
        body: customerEventConfig.body,
        data: {
          appointmentId: appointment.id,
          salonId: appointment.salonId,
          salonName,
          date: appointment.date,
          startTime: appointment.startTime,
        },
      });
    }

    successResponse(res, appointment);
  } catch (error) {
    next(error);
  }
};

// PATCH /appointments/:id/cancel (Müşteri)
const cancel = async (req, res, next) => {
  try {
    const appointment = await Appointment.findByPk(req.params.id);
    if (!appointment) {
      return res.status(404).json({ success: false, message: 'Randevu bulunamadı' });
    }
    if (appointment.customerId !== req.user.id) {
      return res.status(403).json({ success: false, message: 'Bu randevu size ait değil' });
    }
    if (!['PENDING', 'CONFIRMED'].includes(appointment.status)) {
      return res.status(400).json({ success: false, message: 'Bu randevu iptal edilemez' });
    }

    await appointment.update({
      status: 'CANCELLED',
      cancellationReason: req.body.reason || null,
    });

    // #4 — müşteri iptali: salon sahibine tek bildirim.
    const [salon, customer] = await Promise.all([
      Salon.findByPk(appointment.salonId),
      User.findByPk(appointment.customerId, { attributes: ['fullName'] }),
    ]);
    const customerName = customer ? customer.fullName : '';
    await notifySalonOwner({
      salon,
      actorId: req.user.id,
      event: NOTIFICATION_EVENTS.APPOINTMENT_CANCELLED,
      eventId: appointment.id,
      title: 'Randevu iptal edildi',
      body: `${customerName} ${appointment.date} ${appointment.startTime} randevusunu iptal etti`,
      data: {
        appointmentId: appointment.id,
        customerName,
        date: appointment.date,
        startTime: appointment.startTime,
        reason: req.body.reason || null,
      },
    });

    successResponse(res, appointment);
  } catch (error) {
    next(error);
  }
};

module.exports = {
  create,
  getAvailableSlots,
  getMyAppointments,
  getSalonAppointments,
  getSalonCustomers,
  updateStatus,
  cancel,
};
