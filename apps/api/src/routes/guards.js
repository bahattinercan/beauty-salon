const { authenticate } = require('../middlewares/auth');

// #15 — pasif kayıtları listelemek isteyen çağıran (`?includeInactive=true`) salon
// sahibi olmak zorunda. Bayrak yokken uç bugünkü gibi public kalır; böylece mevcut
// istemcilerin sözleşmesi değişmez. Sahiplik kontrolü denetleyicide, yazma
// uçlarındaki kontrolün aynısıyla yapılır.
const authenticateWhenIncludeInactive = (req, res, next) =>
  req.query.includeInactive === 'true' ? authenticate(req, res, next) : next();

module.exports = { authenticateWhenIncludeInactive };
