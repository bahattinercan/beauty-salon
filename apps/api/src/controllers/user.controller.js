const crypto = require('crypto');
const bcrypt = require('bcryptjs');
const { Op } = require('sequelize');
const { sequelize } = require('../config/database');
const { User } = require('../models');
const { successResponse, paginate, paginatedResponse } = require('../utils/helpers');
const { sendEmailChangeOtp } = require('../utils/mailer');

/** `User.role` ENUM değerleri; API'ye sorgu parametresi olarak da kabul edilir. */
const USER_ROLE_VALUES = ['CUSTOMER', 'SALON_OWNER', 'ADMIN'];
/** Arama terimi üst sınırı — `/admin/*` sorgu doğrulayıcılarındaki sınırla aynı. */
const SEARCH_MAX_LENGTH = 100;

// GET /users/me
const getProfile = async (req, res, next) => {
  try {
    const user = await User.findByPk(req.user.id, {
      attributes: ['id', 'email', 'fullName', 'phone', 'avatarUrl', 'role', 'isVerified', 'createdAt'],
    });
    successResponse(res, user);
  } catch (error) {
    next(error);
  }
};

// PATCH /users/me
const updateProfile = async (req, res, next) => {
  try {
    const { fullName, phone, avatarUrl } = req.body;
    const updateData = {};

    if (fullName !== undefined) updateData.fullName = fullName;
    if (phone !== undefined) updateData.phone = phone;
    if (avatarUrl !== undefined) updateData.avatarUrl = avatarUrl;

    await req.user.update(updateData);

    const user = await User.findByPk(req.user.id, {
      attributes: ['id', 'email', 'fullName', 'phone', 'avatarUrl', 'role'],
    });
    successResponse(res, user);
  } catch (error) {
    next(error);
  }
};

// GET /users (Admin)
//
// #28 — arama ve rol filtresi SUNUCUDA uygulanır: istemci yalnız o sayfanın on
// satırını süzerse sonuç "kullanıcı yok" diye yalan söylüyordu ve başlıktaki
// global sayı tabloyla çelişiyordu. `meta.total` artık filtrelenmiş kümenin
// sayısıdır (`/admin/salons` ve `/admin/reviews` ile aynı sözleşme).
const getAllUsers = async (req, res, next) => {
  try {
    const { limit, offset, page } = paginate(req.query.page, req.query.limit);
    const { search, role } = req.query;

    // Sınırda doğrulama: geçersiz rol/uzun arama sessizce yutulmaz, 400 döner.
    if (role !== undefined && role !== '' && !USER_ROLE_VALUES.includes(role)) {
      return res.status(400).json({
        success: false,
        message: `role ${USER_ROLE_VALUES.join(', ')} değerlerinden biri olmalıdır`,
      });
    }
    if (search !== undefined && (typeof search !== 'string' || search.length > SEARCH_MAX_LENGTH)) {
      return res.status(400).json({
        success: false,
        message: `search en fazla ${SEARCH_MAX_LENGTH} karakter olabilir`,
      });
    }

    const conditions = [];
    if (typeof role === 'string' && role !== '') conditions.push({ role });
    const term = typeof search === 'string' ? search.trim() : '';
    if (term !== '') {
      // Ad/e-posta/telefonda büyük-küçük harf duyarsız arama. `sequelize.col()`
      // DB kolon adı bekler (`fullName` → `full_name`), model attribute'u değil.
      const like = `%${term.toLowerCase()}%`;
      const lowerLike = (column) =>
        sequelize.where(sequelize.fn('LOWER', sequelize.col(column)), { [Op.like]: like });
      conditions.push({ [Op.or]: [lowerLike('full_name'), lowerLike('email'), lowerLike('phone')] });
    }

    const where = conditions.length ? { [Op.and]: conditions } : {};

    const { count, rows } = await User.findAndCountAll({
      where,
      attributes: ['id', 'email', 'fullName', 'phone', 'role', 'isActive', 'isVerified', 'createdAt'],
      order: [['createdAt', 'DESC']],
      limit,
      offset,
    });

    successResponse(res, paginatedResponse(rows, count, page, limit));
  } catch (error) {
    next(error);
  }
};

// PATCH /users/:id/toggle-active (Admin)
const toggleActive = async (req, res, next) => {
  try {
    const user = await User.findByPk(req.params.id);
    if (!user) {
      return res.status(404).json({ success: false, message: 'Kullanıcı bulunamadı' });
    }

    // Admin kendi hesabını bu uçtan kapatamaz (#5)
    if (user.id === req.user.id) {
      return res.status(400).json({ success: false, message: 'Kendi hesabınızı pasifleştiremezsiniz' });
    }

    await user.update({ isActive: !user.isActive });
    successResponse(res, { id: user.id, isActive: user.isActive });
  } catch (error) {
    next(error);
  }
};

// POST /users/me/request-email-change
// #30 — e-posta değişikliği KENDİ kolonlarını kullanır (pendingEmail, emailChangeToken,
// emailChangeTokenExpiry). Daha önce `passwordResetToken` repurpose ediliyordu
// (token içine hash + base64 e-posta gömülüyordu), bu yüzden şifre sıfırlama akışıyla
// çakışıyordu. Kolon deseni `salons` tablosundakiyle aynıdır (bkz. `salon.controller.js`).
const requestEmailChange = async (req, res, next) => {
  try {
    const { newEmail } = req.body;

    if (!newEmail || !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(newEmail)) {
      return res.status(400).json({ success: false, message: 'Geçerli bir e-posta adresi girin' });
    }
    if (newEmail === req.user.email) {
      return res.status(400).json({ success: false, message: 'Yeni e-posta mevcut ile aynı' });
    }

    // Yeni e-postanın başka bir kullanıcıda kayıtlı olmadığını kontrol et
    const existing = await User.findOne({ where: { email: newEmail } });
    if (existing) {
      return res.status(409).json({ success: false, message: 'Bu e-posta adresi zaten kullanımda' });
    }

    const otp = crypto.randomInt(100000, 999999).toString();
    const hashedOtp = await bcrypt.hash(otp, 10);
    const expiry = new Date(Date.now() + 10 * 60 * 1000); // 10 dakika

    await req.user.update({
      pendingEmail: newEmail,
      emailChangeToken: hashedOtp,
      emailChangeTokenExpiry: expiry,
    });

    await sendEmailChangeOtp(req.user.email, req.user.fullName, otp);

    successResponse(res, { message: 'Doğrulama kodu mevcut e-posta adresinize gönderildi' });
  } catch (error) {
    next(error);
  }
};

// POST /users/me/confirm-email-change
const confirmEmailChange = async (req, res, next) => {
  try {
    const { token } = req.body;

    if (!token) {
      return res.status(400).json({ success: false, message: 'Doğrulama kodu gerekli' });
    }

    const user = await User.findByPk(req.user.id);

    if (!user.emailChangeToken || !user.pendingEmail) {
      return res.status(400).json({ success: false, message: 'Aktif bir e-posta değişiklik isteği yok' });
    }

    if (new Date() > user.emailChangeTokenExpiry) {
      await user.update({ pendingEmail: null, emailChangeToken: null, emailChangeTokenExpiry: null });
      return res.status(400).json({ success: false, message: 'Doğrulama kodunun süresi dolmuş' });
    }

    const isValid = await bcrypt.compare(token, user.emailChangeToken);
    if (!isValid) {
      return res.status(400).json({ success: false, message: 'Doğrulama kodu hatalı' });
    }

    const newEmail = user.pendingEmail;
    await user.update({
      email: newEmail,
      pendingEmail: null,
      emailChangeToken: null,
      emailChangeTokenExpiry: null,
    });

    successResponse(res, { message: 'E-posta başarıyla güncellendi', email: newEmail });
  } catch (error) {
    next(error);
  }
};

module.exports = { getProfile, updateProfile, getAllUsers, toggleActive, requestEmailChange, confirmEmailChange };
