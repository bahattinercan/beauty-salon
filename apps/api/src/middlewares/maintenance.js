const { getSetting } = require('../services/settings.service');

module.exports = async function maintenance(req, res, next) {
  const path = req.path;
  if (path === '/health' || path.startsWith('/auth/') || path === '/settings' || path.startsWith('/settings/')) return next();
  try {
    if (!(await getSetting('maintenanceModeEnabled'))) return next();
    return res.status(503).json({ success: false, message: 'Sistem bakım modunda. Lütfen daha sonra tekrar deneyin.' });
  } catch (error) {
    return next(error);
  }
};
