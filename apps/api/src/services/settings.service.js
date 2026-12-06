const { Setting } = require('../models');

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

const validators = {
  platformName: (v) => typeof v === 'string' && v.trim().length >= 2 && v.trim().length <= 100,
  contactEmail: (v) => typeof v === 'string' && /^[^\s@]+@[^\s@]+\.[^\s@]{2,}$/.test(v),
  supportPhone: (v) => typeof v === 'string' && (v === '' || /^\+?[0-9][0-9\s()-]{5,19}$/.test(v)),
  maxLoginAttempts: (v) => Number.isInteger(v) && v >= 1 && v <= 10,
  tokenDuration: (v) => ['15', '30', '60', '120'].includes(String(v)),
  rateLimitingEnabled: (v) => typeof v === 'boolean',
  emailNotificationsEnabled: (v) => typeof v === 'boolean',
  newSalonNotificationsEnabled: (v) => typeof v === 'boolean',
  newReviewNotificationsEnabled: (v) => typeof v === 'boolean',
  maintenanceModeEnabled: (v) => typeof v === 'boolean',
  language: (v) => ['tr', 'en', 'system'].includes(v),
};

async function getSettings() {
  const rows = await Setting.findAll();
  const values = Object.fromEntries(rows.map(({ key, value }) => [key, value]));
  return Object.fromEntries(Object.entries(DEFAULTS).map(([key, fallback]) => [
    key,
    validators[key](values[key]) ? values[key] : fallback,
  ]));
}

async function getSetting(key) {
  const settings = await getSettings();
  return settings[key];
}

async function getConfiguredSetting(key) {
  const row = await Setting.findByPk(key);
  return row && validators[key]?.(row.value) ? row.value : undefined;
}

module.exports = { DEFAULTS, getSettings, getSetting, getConfiguredSetting };
