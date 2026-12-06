const supertest = require('supertest');
const { expect } = require('chai');
const jwt = require('jsonwebtoken');
const app = require('../src/app');
const { syncDB, seedTestData } = require('./setup');

const request = supertest(app);
const JWT_SECRET = process.env.JWT_SECRET || 'test-jwt-secret-key-for-unit-tests-only-32chars!';

const tokenFor = (user) =>
  jwt.sign({ sub: user.id, email: user.email, role: user.role }, JWT_SECRET, { expiresIn: '1h' });

describe('Settings API', () => {
  let admin, owner, adminToken, ownerToken;

  before(async () => {
    await syncDB();
    const data = await seedTestData();
    admin = data.users.admin;
    owner = data.users.owner1 || data.users.admin;
    adminToken = tokenFor(admin);
    ownerToken = tokenFor(owner);
  });

  describe('GET /settings', () => {
    it('varsayılan ayarları döndürür', async () => {
      const res = await request
        .get('/api/v1/settings')
        .set('Authorization', `Bearer ${adminToken}`);

      expect(res.status).to.equal(200);
      expect(res.body.success).to.equal(true);
      expect(res.body.data.platformName).to.equal('Beauty Salon');
      expect(res.body.data.maxLoginAttempts).to.equal(5);
      expect(res.body.data.maintenanceModeEnabled).to.equal(false);
    });

    it('token yoksa 401', async () => {
      const res = await request.get('/api/v1/settings');
      expect(res.status).to.equal(401);
    });

    it('salon sahibi erişemez (403)', async () => {
      const res = await request
        .get('/api/v1/settings')
        .set('Authorization', `Bearer ${ownerToken}`);
      expect(res.status).to.equal(403);
    });

    it('language varsayılanı system döner', async () => {
      const res = await request
        .get('/api/v1/settings')
        .set('Authorization', `Bearer ${adminToken}`);

      expect(res.status).to.equal(200);
      expect(res.body.data.language).to.equal('system');
    });
  });

  describe('PUT /settings', () => {
    it('ayarları kaydeder ve geri okunur', async () => {
      const res = await request
        .put('/api/v1/settings')
        .set('Authorization', `Bearer ${adminToken}`)
        .send({
          platformName: 'Güzellik Merkezi Pro',
          supportPhone: '+90 555 123 45 67',
          maintenanceModeEnabled: true,
        });

      expect(res.status).to.equal(200);
      expect(res.body.data.platformName).to.equal('Güzellik Merkezi Pro');
      expect(res.body.data.supportPhone).to.equal('+90 555 123 45 67');
      expect(res.body.data.maintenanceModeEnabled).to.equal(true);

      const again = await request
        .get('/api/v1/settings')
        .set('Authorization', `Bearer ${adminToken}`);
      expect(again.body.data.platformName).to.equal('Güzellik Merkezi Pro');
    });

    it('bilinmeyen anahtarı yok sayar, bilinen geçersiz değeri alan adıyla reddeder', async () => {
      const { Setting } = require('../src/models');
      const res = await request.put('/api/v1/settings').set('Authorization', `Bearer ${adminToken}`).send({ arbitrarySetting: true });
      expect(res.status).to.equal(200);
      expect(await Setting.findByPk('arbitrarySetting')).to.equal(null);
      const invalid = await request.put('/api/v1/settings').set('Authorization', `Bearer ${adminToken}`).send({ maintenanceModeEnabled: 'yes' });
      expect(invalid.status).to.equal(400);
      expect(invalid.body.message).to.include('maintenanceModeEnabled');
    });

    it('bakım ayarı APIyi kapatır, health/auth/settings erişimini açık tutar', async () => {
      await request.put('/api/v1/settings').set('Authorization', `Bearer ${adminToken}`).send({ maintenanceModeEnabled: true });
      const unavailable = await request.get('/api/v1/salons');
      expect(unavailable.status).to.equal(503);
      expect(unavailable.body).to.include({ success: false });
      expect(unavailable.body.message).to.include('bakım');
      expect((await request.get('/api/v1/health')).status).to.equal(200);
      expect((await request.post('/api/v1/auth/login').send({})).status).to.equal(400);
      expect((await request.get('/api/v1/settings').set('Authorization', `Bearer ${adminToken}`)).status).to.equal(200);
      await request.put('/api/v1/settings').set('Authorization', `Bearer ${adminToken}`).send({ maintenanceModeEnabled: false });
    });    it('kısmi güncelleme diğer ayarları bozmaz', async () => {
      await request
        .put('/api/v1/settings')
        .set('Authorization', `Bearer ${adminToken}`)
        .send({ maxLoginAttempts: 10 });

      const res = await request
        .get('/api/v1/settings')
        .set('Authorization', `Bearer ${adminToken}`);

      expect(res.body.data.maxLoginAttempts).to.equal(10);
      expect(res.body.data.platformName).to.equal('Güzellik Merkezi Pro');
    });

    it('boş gövde 200 döner (no-op)', async () => {
      const res = await request
        .put('/api/v1/settings')
        .set('Authorization', `Bearer ${adminToken}`)
        .send({});
      expect(res.status).to.equal(200);
      expect(res.body.data).to.be.an('object');
    });

    it('language güncellenir ve geri okunur', async () => {
      const res = await request
        .put('/api/v1/settings')
        .set('Authorization', `Bearer ${adminToken}`)
        .send({ language: 'en' });

      expect(res.status).to.equal(200);
      expect(res.body.data.language).to.equal('en');

      const again = await request
        .get('/api/v1/settings')
        .set('Authorization', `Bearer ${adminToken}`);
      expect(again.body.data.language).to.equal('en');
    });

    it('geçersiz language 400 döner, değer değişmez', async () => {
      const res = await request
        .put('/api/v1/settings')
        .set('Authorization', `Bearer ${adminToken}`)
        .send({ language: 'de' });

      expect(res.status).to.equal(400);
      expect(res.body.success).to.equal(false);

      const again = await request
        .get('/api/v1/settings')
        .set('Authorization', `Bearer ${adminToken}`);
      expect(again.body.data.language).to.equal('en');
    });
  // #44 — geçersiz değer yazılmaz: 400 + alan adı, kayıtlı değer değişmez.
  describe('PUT /settings — doğrulama (#44)', () => {
    const expectRejected = async (payload, field) => {
      const before = await request
        .get('/api/v1/settings')
        .set('Authorization', `Bearer ${adminToken}`);

      const res = await request
        .put('/api/v1/settings')
        .set('Authorization', `Bearer ${adminToken}`)
        .send(payload);

      expect(res.status).to.equal(400);
      expect(res.body.success).to.equal(false);
      expect(res.body.errors).to.be.an('array');
      expect(res.body.errors.map((e) => e.field)).to.include(field);

      const after = await request
        .get('/api/v1/settings')
        .set('Authorization', `Bearer ${adminToken}`);
      expect(after.body.data).to.deep.equal(before.body.data);
      return res;
    };

    it('maxLoginAttempts sayı değilse 400 döner, NaN/null yazılmaz', async () => {
      await expectRejected({ maxLoginAttempts: null }, 'maxLoginAttempts');
      await expectRejected({ maxLoginAttempts: 'beş' }, 'maxLoginAttempts');
      await expectRejected({ maxLoginAttempts: 2.5 }, 'maxLoginAttempts');
    });

    it('maxLoginAttempts aralığı 1-10: 0 ve 11 reddedilir', async () => {
      await expectRejected({ maxLoginAttempts: 0 }, 'maxLoginAttempts');
      await expectRejected({ maxLoginAttempts: 11 }, 'maxLoginAttempts');
      await expectRejected({ maxLoginAttempts: -3 }, 'maxLoginAttempts');
    });

    it('maxLoginAttempts sınır değerleri (1 ve 10) kabul edilir', async () => {
      for (const value of [1, 10]) {
        const res = await request
          .put('/api/v1/settings')
          .set('Authorization', `Bearer ${adminToken}`)
          .send({ maxLoginAttempts: value });

        expect(res.status).to.equal(200);
        expect(res.body.data.maxLoginAttempts).to.equal(value);
      }
    });

    it('boş veya çok uzun platformName reddedilir', async () => {
      await expectRejected({ platformName: '   ' }, 'platformName');
      await expectRejected({ platformName: 'a'.repeat(101) }, 'platformName');
    });

    it('geçersiz iletişim e-postası reddedilir, geçerlisi kabul edilir', async () => {
      await expectRejected({ contactEmail: 'destek@' }, 'contactEmail');
      await expectRejected({ contactEmail: '' }, 'contactEmail');

      const ok = await request
        .put('/api/v1/settings')
        .set('Authorization', `Bearer ${adminToken}`)
        .send({ contactEmail: 'destek@beautysalon.com' });
      expect(ok.status).to.equal(200);
      expect(ok.body.data.contactEmail).to.equal('destek@beautysalon.com');
    });

    it('destek telefonu: biçimsiz değer reddedilir, boş değer kabul edilir', async () => {
      await expectRejected({ supportPhone: 'telefon yok' }, 'supportPhone');

      const ok = await request
        .put('/api/v1/settings')
        .set('Authorization', `Bearer ${adminToken}`)
        .send({ supportPhone: '' });
      expect(ok.status).to.equal(200);
      expect(ok.body.data.supportPhone).to.equal('');
    });

    it('tokenDuration yalnız izinli seçeneklerden biri olabilir', async () => {
      await expectRejected({ tokenDuration: '45' }, 'tokenDuration');

      const ok = await request
        .put('/api/v1/settings')
        .set('Authorization', `Bearer ${adminToken}`)
        .send({ tokenDuration: '60' });
      expect(ok.status).to.equal(200);
      expect(ok.body.data.tokenDuration).to.equal('60');
    });

    it('boolean alanlara boolean olmayan değer yazılamaz', async () => {
      await expectRejected({ maintenanceModeEnabled: 'evet' }, 'maintenanceModeEnabled');
    });

    it('birden çok geçersiz alan tek yanıtta alan adlarıyla döner', async () => {
      const res = await request
        .put('/api/v1/settings')
        .set('Authorization', `Bearer ${adminToken}`)
        .send({ platformName: '', contactEmail: 'yok', maxLoginAttempts: 99 });

      expect(res.status).to.equal(400);
      expect(res.body.errors.map((e) => e.field)).to.include.members([
        'platformName',
        'contactEmail',
        'maxLoginAttempts',
      ]);
      expect(res.body.errors.every((e) => typeof e.message === 'string' && e.message.length > 0)).to.equal(
        true
      );
    });
  });

  });
});
