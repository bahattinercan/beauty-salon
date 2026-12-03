const supertest = require('supertest');
const { expect } = require('chai');
const jwt = require('jsonwebtoken');
const app = require('../src/app');
const { syncDB, seedTestData, teardownDB } = require('./setup');

const JWT_SECRET = process.env.JWT_SECRET || 'test-jwt-secret-key-for-unit-tests-only-32chars!';

const createToken = (user) => jwt.sign(
  { sub: user.id, email: user.email, role: user.role },
  JWT_SECRET,
  { expiresIn: '15m' }
);

// Postgres `uuid` kolonuna giden biçimsiz değer sürücüde
// `invalid input syntax for type uuid` üretip 500'e düşüyordu; sözleşme 404 (#16).
const MALFORMED_ID = 'not-a-uuid';

describe('Malformed UUID path params (#16)', () => {
  let tokens;

  before(async () => {
    await syncDB();
    const data = await seedTestData();
    const { admin, owner1, customer } = data.users;
    tokens = {
      public: null,
      admin: createToken(admin),
      owner: createToken(owner1),
      customer: createToken(customer),
    };
  });

  after(async () => {
    await teardownDB();
  });

  // Her satır: router, yol parametresi ve o kaynağın 404 mesajı.
  const cases = [
    { method: 'get', path: `/api/v1/services/${MALFORMED_ID}`, as: 'public', message: 'Hizmet bulunamadı' },
    { method: 'patch', path: `/api/v1/services/${MALFORMED_ID}`, as: 'owner', message: 'Hizmet bulunamadı' },
    { method: 'delete', path: `/api/v1/services/${MALFORMED_ID}`, as: 'owner', message: 'Hizmet bulunamadı' },
    { method: 'get', path: `/api/v1/services/salons/${MALFORMED_ID}/services`, as: 'public', message: 'Salon bulunamadı' },
    { method: 'get', path: `/api/v1/products/${MALFORMED_ID}`, as: 'public', message: 'Ürün bulunamadı' },
    { method: 'patch', path: `/api/v1/products/${MALFORMED_ID}`, as: 'owner', message: 'Ürün bulunamadı' },
    { method: 'delete', path: `/api/v1/products/${MALFORMED_ID}`, as: 'owner', message: 'Ürün bulunamadı' },
    { method: 'patch', path: `/api/v1/staff/${MALFORMED_ID}`, as: 'owner', message: 'Çalışan bulunamadı' },
    { method: 'delete', path: `/api/v1/staff/${MALFORMED_ID}`, as: 'owner', message: 'Çalışan bulunamadı' },
    { method: 'patch', path: `/api/v1/reviews/${MALFORMED_ID}/reply`, as: 'owner', message: 'Yorum bulunamadı' },
    { method: 'patch', path: `/api/v1/reviews/${MALFORMED_ID}/toggle-visibility`, as: 'admin', message: 'Yorum bulunamadı' },
    { method: 'get', path: `/api/v1/reviews/salon/${MALFORMED_ID}`, as: 'public', message: 'Salon bulunamadı' },
    { method: 'patch', path: `/api/v1/notifications/${MALFORMED_ID}/read`, as: 'customer', message: 'Bildirim bulunamadı' },
    { method: 'delete', path: `/api/v1/notifications/${MALFORMED_ID}`, as: 'customer', message: 'Bildirim bulunamadı' },
    { method: 'patch', path: `/api/v1/users/${MALFORMED_ID}/toggle-active`, as: 'admin', message: 'Kullanıcı bulunamadı' },
    { method: 'patch', path: `/api/v1/categories/${MALFORMED_ID}`, as: 'admin', message: 'Kategori bulunamadı' },
    { method: 'delete', path: `/api/v1/categories/${MALFORMED_ID}`, as: 'admin', message: 'Kategori bulunamadı' },
    { method: 'patch', path: `/api/v1/admin/reviews/${MALFORMED_ID}/reply`, as: 'admin', message: 'Yorum bulunamadı' },
    { method: 'delete', path: `/api/v1/admin/reviews/${MALFORMED_ID}`, as: 'admin', message: 'Yorum bulunamadı' },
    { method: 'post', path: `/api/v1/favorites/${MALFORMED_ID}`, as: 'customer', message: 'Salon bulunamadı' },
    { method: 'get', path: `/api/v1/favorites/${MALFORMED_ID}/check`, as: 'customer', message: 'Salon bulunamadı' },
    // #16 öncesinde korunan router'lar: regresyon aynı sözleşmeyi doğrular
    { method: 'get', path: `/api/v1/salons/${MALFORMED_ID}`, as: 'public', message: 'Salon bulunamadı' },
    { method: 'get', path: `/api/v1/appointments/salon/${MALFORMED_ID}`, as: 'owner', message: 'Salon bulunamadı' },
    { method: 'patch', path: `/api/v1/appointments/${MALFORMED_ID}/status`, as: 'owner', message: 'Randevu bulunamadı' },
    { method: 'patch', path: `/api/v1/appointments/${MALFORMED_ID}/cancel`, as: 'customer', message: 'Randevu bulunamadı' },
  ];

  cases.forEach(({ method, path, as, message }) => {
    it(`${method.toUpperCase()} ${path} -> 404 "${message}"`, async () => {
      const request = supertest(app)[method](path);
      if (tokens[as]) request.set('Authorization', `Bearer ${tokens[as]}`);

      const res = await request.send({});

      expect(res.status).to.equal(404);
      expect(res.body.success).to.equal(false);
      expect(res.body.message).to.equal(message);
    });
  });

  it('well-formed but unknown id still reaches the controller 404', async () => {
    const res = await supertest(app)
      .get('/api/v1/services/00000000-0000-0000-0000-000000000000');

    expect(res.status).to.equal(404);
    expect(res.body.message).to.equal('Hizmet bulunamadı');
  });
});
