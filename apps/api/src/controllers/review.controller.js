const { sequelize } = require('../config/database');
const { Review, Appointment, Salon, User, Service } = require('../models');
const { successResponse, paginate, paginatedResponse, paginationMeta } = require('../utils/helpers');
const { NOTIFICATION_EVENTS, notifySalonOwner, notifyUser } = require('../utils/notificationEvents');

// POST /reviews
const create = async (req, res, next) => {
  try {
    const { appointmentId, rating, comment, images } = req.body;

    const appointment = await Appointment.findByPk(appointmentId, {
      include: [{ model: Review, as: 'review' }],
    });

    if (!appointment) {
      return res.status(404).json({ success: false, message: 'Randevu bulunamadı' });
    }
    if (appointment.customerId !== req.user.id) {
      return res.status(403).json({ success: false, message: 'Bu randevu size ait değil' });
    }
    if (appointment.status !== 'COMPLETED') {
      return res.status(400).json({ success: false, message: 'Sadece tamamlanan randevulara yorum yapılabilir' });
    }
    if (appointment.review) {
      return res.status(400).json({ success: false, message: 'Bu randevuya zaten yorum yapılmış' });
    }

    // Transaction: review + salon rating güncelle
    const review = await sequelize.transaction(async (t) => {
      const newReview = await Review.create({
        customerId: req.user.id,
        salonId: appointment.salonId,
        appointmentId,
        rating,
        comment,
        images: images || [],
      }, { transaction: t });

      // Salon rating ortalamasını güncelle
      const result = await Review.findAll({
        where: { salonId: appointment.salonId, isVisible: true },
        attributes: [
          [sequelize.fn('AVG', sequelize.col('rating')), 'avgRating'],
          [sequelize.fn('COUNT', sequelize.col('id')), 'count'],
        ],
        raw: true,
        transaction: t,
      });

      await Salon.update({
        ratingAvg: Math.round((parseFloat(result[0].avgRating) || 0) * 10) / 10,
        reviewCount: parseInt(result[0].count) || 0,
      }, {
        where: { id: appointment.salonId },
        transaction: t,
      });

      return newReview;
    });

    const result = await Review.findByPk(review.id, {
      include: [
        { model: User, as: 'customer', attributes: ['id', 'fullName', 'avatarUrl'] },
      ],
    });

    // #4 — yeni yorum olayı: salon sahibine tek bildirim.
    const salon = await Salon.findByPk(appointment.salonId);
    const customerName = result.customer ? result.customer.fullName : '';
    await notifySalonOwner({
      salon,
      actorId: req.user.id,
      event: NOTIFICATION_EVENTS.REVIEW_CREATED,
      eventId: result.id,
      title: 'Yeni yorum',
      body: `${customerName} salona ${rating} yıldız verdi`,
      data: {
        reviewId: result.id,
        appointmentId,
        customerName,
        rating,
        comment: comment || null,
      },
    });

    successResponse(res, result, 201);
  } catch (error) {
    next(error);
  }
};

// GET /reviews/salon/:salonId
const getBySalon = async (req, res, next) => {
  try {
    const { limit, offset, page } = paginate(req.query.page, req.query.limit);

    const { count, rows } = await Review.findAndCountAll({
      where: { salonId: req.params.salonId, isVisible: true },
      include: [
        { model: User, as: 'customer', attributes: ['id', 'fullName', 'avatarUrl'] },
        {
          model: Appointment, as: 'appointment',
          attributes: ['id'],
          include: [{ model: Service, as: 'service', attributes: ['name'] }],
        },
      ],
      order: [['createdAt', 'DESC']],
      limit,
      offset,
    });

    // #5 — "yanıtsız" sayacı yüklenen sayfayı değil salonun tüm yorumlarını sayar.
    // `meta.unanswered` additive: mevcut `meta` alanları ve `data` dizisi korunur.
    const unanswered = await Review.count({
      where: { salonId: req.params.salonId, isVisible: true, salonReply: null },
    });
    const paginated = paginatedResponse(rows, count, page, limit);

    successResponse(res, {
      ...paginated,
      meta: { ...paginated.meta, unanswered },
    });
  } catch (error) {
    next(error);
  }
};

// GET /reviews/my — sayfalı (#17). `data` dizi kalır, sayfa bilgisi `meta`ya eklenir.
const getMyReviews = async (req, res, next) => {
  try {
    const { page, limit, offset } = paginate(req.query.page, req.query.limit);

    const { count, rows } = await Review.findAndCountAll({
      where: { customerId: req.user.id },
      include: [
        { model: Salon, as: 'salon', attributes: ['id', 'name', 'logoUrl'] },
      ],
      order: [['createdAt', 'DESC']],
      limit,
      offset,
      distinct: true,
    });

    successResponse(res, rows, 200, paginationMeta(count, page, limit));
  } catch (error) {
    next(error);
  }
};

// PATCH /reviews/:id/reply (Salon owner)
const reply = async (req, res, next) => {
  try {
    const review = await Review.findByPk(req.params.id, {
      include: [{ model: Salon, as: 'salon', attributes: ['id', 'name', 'ownerId'] }],
    });

    if (!review) {
      return res.status(404).json({ success: false, message: 'Yorum bulunamadı' });
    }
    if (review.salon.ownerId !== req.user.id) {
      return res.status(403).json({ success: false, message: 'Bu salona ait bir yorum değil' });
    }

    await review.update({
      salonReply: req.body.reply,
      salonReplyAt: new Date(),
    });

    // #17 — notify customer when the salon owner replies to their review.
    const salonName = review.salon ? review.salon.name : '';
    await notifyUser({
      userId: review.customerId,
      actorId: req.user.id,
      event: NOTIFICATION_EVENTS.REVIEW_REPLIED,
      eventId: review.id,
      title: 'Yorumunuza yanıt verildi',
      body: `${salonName} yorumunuza yanıt verdi`,
      data: {
        reviewId: review.id,
        salonId: review.salonId,
        salonName,
      },
    });

    successResponse(res, review);
  } catch (error) {
    next(error);
  }
};

// PATCH /reviews/:id/toggle-visibility (Admin)
const toggleVisibility = async (req, res, next) => {
  try {
    const review = await Review.findByPk(req.params.id);
    if (!review) {
      return res.status(404).json({ success: false, message: 'Yorum bulunamadı' });
    }

    // Görünürlük + salon puanının yeniden hesabı tek transaction'da
    // (create ve admin.controller.deleteReview ile aynı desen) — #10
    const result = await sequelize.transaction(async (t) => {
      await review.update({ isVisible: !review.isVisible }, { transaction: t });

      const rows = await Review.findAll({
        where: { salonId: review.salonId, isVisible: true },
        attributes: [
          [sequelize.fn('AVG', sequelize.col('rating')), 'avgRating'],
          [sequelize.fn('COUNT', sequelize.col('id')), 'count'],
        ],
        raw: true,
        transaction: t,
      });

      const ratingAvg = Math.round((parseFloat(rows[0].avgRating) || 0) * 10) / 10;
      const reviewCount = parseInt(rows[0].count, 10) || 0;

      await Salon.update({ ratingAvg, reviewCount }, {
        where: { id: review.salonId },
        transaction: t,
      });

      return { id: review.id, isVisible: review.isVisible, ratingAvg, reviewCount };
    });

    successResponse(res, result);
  } catch (error) {
    next(error);
  }
};

module.exports = { create, getBySalon, getMyReviews, reply, toggleVisibility };
