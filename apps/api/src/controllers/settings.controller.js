const { Setting } = require('../models');
const { successResponse } = require('../utils/helpers');

// Varsayılan ayarlar — DB'de yoksa bunlarla doldurulur
const DEFAULTS = {
  platformName: 'Beauty Salon',
  contactEmail: 'info@beautysalon.com',
  supportPhone: '',
  maxLoginAttempts: 5,
  tokenDuration: '30',
  rateLimitingEnabled: true,
  emailNotificationsEnabled: true,
  newSalonNotificationsEnabled: true,
  newReviewNotificationsEnabled: true,
  maintenanceModeEnabled: false,
  language: 'system',
};

// language için kabul edilen değerler
const ALLOWED_LANGUAGES = ['tr', 'en', 'system'];

/**
 * #44 — PUT /settings artık yazmadan önce doğrular. Kurallar panel ile aynıdır;
 * geçersiz değer 400 + alan adı ile döner, veritabanına YAZILMAZ.
 *
 * `maxLoginAttempts`: pozitif tam sayı, **1-10** aralığı (kayıtlı varsayılan 5).
 * Aralık dar tutuldu: 0 kilitlenme, çok büyük değer brute-force limitini etkisiz
 * kılar; 10 üstü hiçbir kurulumda anlamlı değil.
 */
const MAX_LOGIN_ATTEMPTS_MIN = 1;
const MAX_LOGIN_ATTEMPTS_MAX = 10;
const PLATFORM_NAME_MIN = 2;
const PLATFORM_NAME_MAX = 100;
const CONTACT_EMAIL_MAX = 120;
const TOKEN_DURATIONS = ['15', '30', '60', '120'];
const EMAIL_PATTERN = /^[^\s@]+@[^\s@]+\.[^\s@]{2,}$/;
// '+90 555 123 45 67', '+902161234567', '0212 000 00 00'
const PHONE_PATTERN = /^\+?[0-9][0-9\s()-]{5,19}$/;
const BOOLEAN_KEYS = [
  'rateLimitingEnabled',
  'emailNotificationsEnabled',
  'newSalonNotificationsEnabled',
  'newReviewNotificationsEnabled',
  'maintenanceModeEnabled',
];

const isBlank = (value) => typeof value !== 'string' || value.trim() === '';

/**
 * Gövdedeki HER alan için kural; gövdede olmayan anahtar doğrulanmaz (kısmi
 * güncelleme korunur). Dönen dizi: `[{ field, message }]`.
 */
function validateSettings(body) {
  const errors = [];
  const fail = (field, message) => errors.push({ field, message });
  const has = (key) => Object.prototype.hasOwnProperty.call(body, key);

  if (has('platformName')) {
    const value = body.platformName;
    if (isBlank(value)) {
      fail('platformName', 'platformName zorunludur');
    } else if (value.trim().length < PLATFORM_NAME_MIN || value.trim().length > PLATFORM_NAME_MAX) {
      fail(
        'platformName',
        `platformName ${PLATFORM_NAME_MIN}-${PLATFORM_NAME_MAX} karakter olmalıdır`
      );
    }
  }

  if (has('contactEmail')) {
    const value = body.contactEmail;
    if (isBlank(value)) {
      fail('contactEmail', 'contactEmail zorunludur');
    } else if (value.trim().length > CONTACT_EMAIL_MAX || !EMAIL_PATTERN.test(value.trim())) {
      fail('contactEmail', 'contactEmail geçerli bir e-posta olmalıdır');
    }
  }

  // Destek telefonu boş olabilir (varsayılanı ''), doluysa biçimi geçerli olmalı.
  if (has('supportPhone') && !isBlank(body.supportPhone)) {
    if (typeof body.supportPhone !== 'string' || !PHONE_PATTERN.test(body.supportPhone.trim())) {
      fail('supportPhone', "supportPhone geçerli bir telefon numarası olmalıdır (ör. +90 555 123 45 67)");
    }
  }

  if (has('maxLoginAttempts')) {
    const value = body.maxLoginAttempts;
    if (typeof value !== 'number' || !Number.isInteger(value)) {
      fail('maxLoginAttempts', 'maxLoginAttempts bir tam sayı olmalıdır');
    } else if (value < MAX_LOGIN_ATTEMPTS_MIN || value > MAX_LOGIN_ATTEMPTS_MAX) {
      fail(
        'maxLoginAttempts',
        `maxLoginAttempts ${MAX_LOGIN_ATTEMPTS_MIN}-${MAX_LOGIN_ATTEMPTS_MAX} arasında olmalıdır`
      );
    }
  }

  if (has('tokenDuration')) {
    if (!TOKEN_DURATIONS.includes(String(body.tokenDuration))) {
      fail('tokenDuration', `tokenDuration yalnız ${TOKEN_DURATIONS.join(', ')} olabilir`);
    }
  }

  for (const key of BOOLEAN_KEYS) {
    if (has(key) && typeof body[key] !== 'boolean') {
      fail(key, `${key} true veya false olmalıdır`);
    }
  }

  if (has('language') && !ALLOWED_LANGUAGES.includes(body.language)) {
    fail('language', "language 'tr', 'en' veya 'system' olmalıdır");
  }

  return errors;
}

// GET /settings (Admin)
const getSettings = async (req, res, next) => {
  try {
    const rows = await Setting.findAll();
    const settings = { ...DEFAULTS };
    for (const row of rows) settings[row.key] = row.value;
    successResponse(res, settings);
  } catch (error) {
    next(error);
  }
};

// PUT /settings (Admin) — { key: value, ... }
const updateSettings = async (req, res, next) => {
  try {
    const body = req.body && typeof req.body === 'object' ? req.body : {};

    // #44 — geçersiz gövde yazılmaz: 400 + hangi alanın neden reddedildiği.
    const errors = validateSettings(body);
    if (errors.length > 0) {
      return res.status(400).json({
        success: false,
        // İlk alanın mesajı özet olarak da verilir: panel `message` alanını basıyor.
        message: errors[0].message,
        errors,
      });
    }

    for (const [key, value] of Object.entries(body)) {
      await Setting.upsert({ key, value });
    }

    const rows = await Setting.findAll();
    const settings = { ...DEFAULTS };
    for (const row of rows) settings[row.key] = row.value;

    successResponse(res, settings);
  } catch (error) {
    next(error);
  }
};

module.exports = { getSettings, updateSettings };
