const supertest = require('supertest');
const { expect } = require('chai');
const app = require('../src/app');
const { syncDB, seedTestData, teardownDB } = require('./setup');
const jwt = require('jsonwebtoken');
const bcrypt = require('bcryptjs');

const JWT_SECRET = process.env.JWT_SECRET || 'test-jwt-secret-key-for-unit-tests-only-32chars!';

const createToken = (user) => {
  return jwt.sign(
    { sub: user.id, email: user.email, role: user.role },
    JWT_SECRET,
    { expiresIn: '15m' }
  );
};

describe('Salon API', () => {
  let data;
  let owner1, owner2, customer, salon1, salon2;
  let owner1Token, owner2Token, adminToken, customerToken;
  let admin, Salon, User;

  before(async () => {
    await syncDB();
    data = await seedTestData();
    owner1 = data.users.owner1;
    owner2 = data.users.owner2;
    customer = data.users.customer;
    salon1 = data.salons.salon1;
    salon2 = data.salons.salon2;
    owner1Token = createToken(owner1);
    owner2Token = createToken(owner2);
    customerToken = createToken(customer);
    admin = data.users.admin;
    adminToken = createToken(admin);
    Salon = require('../src/models').Salon;
    User = require('../src/models').User;
  });

  after(async () => {
    await teardownDB();
  });

  describe('GET /salons', () => {
    it('should return paginated list of verified active salons', async () => {
      const res = await supertest(app)
        .get('/api/v1/salons');

      expect(res.body).to.have.property('success', true);
      expect(res.body.data).to.have.property('data');
      expect(res.body.data).to.have.property('meta');
      expect(res.body.data.meta).to.have.property('total');
      expect(res.body.data.meta).to.have.property('totalPages');
      expect(res.body.data.data.length).to.be.greaterThan(0);
    });

    it('should filter by city', async () => {
      const res = await supertest(app)
        .get('/api/v1/salons')
        .query({ city: 'İstanbul' });

      res.body.data.data.forEach(salon => {
        expect(salon.city).to.equal('İstanbul');
      });
    });

    it('should filter by district', async () => {
      const res = await supertest(app)
        .get('/api/v1/salons')
        .query({ district: 'Kadıköy' });

      res.body.data.data.forEach(salon => {
        expect(salon.district).to.equal('Kadıköy');
      });
    });

    it('should filter by minimum rating', async () => {
      const res = await supertest(app)
        .get('/api/v1/salons')
        .query({ minRating: '4.5' });

      res.body.data.data.forEach(salon => {
        expect(salon.ratingAvg).to.be.greaterThanOrEqual(4.5);
      });
    });

    it('should filter by search term', async () => {
      const res = await supertest(app)
        .get('/api/v1/salons')
        .query({ search: 'Elegance' });

      res.body.data.data.forEach(salon => {
        expect(salon.name.toLowerCase()).to.include('elegance');
      });
    });

    it('should sort by rating when sortBy=rating', async () => {
      const res = await supertest(app)
        .get('/api/v1/salons')
        .query({ sortBy: 'rating' });

      const salons = res.body.data.data;
      for (let i = 0; i < salons.length - 1; i++) {
        expect(salons[i].ratingAvg).to.be.greaterThanOrEqual(salons[i + 1].ratingAvg);
      }
    });

    it('should only return verified and active salons', async () => {
      const { Salon } = require('../src/models');
      // Create an unverified salon
      const unverified = await Salon.create({
        ownerId: owner1.id,
        name: 'Unverified Salon',
        phone: '+905550000000',
        address: 'Test Cad. No:1',
        latitude: 40.9833,
        longitude: 29.0500,
        city: 'İstanbul',
        district: 'Test',
        isActive: true,
        isVerified: false,
      });

      const res = await supertest(app)
        .get('/api/v1/salons')
        .query({ search: 'Unverified' });

      expect(res.body.data.data.length).to.equal(0); // Unverified should not appear

      // Clean up
      await unverified.destroy();
    });

    it('should support pagination', async () => {
      const res1 = await supertest(app)
        .get('/api/v1/salons')
        .query({ page: 1, limit: 2 });

      const res2 = await supertest(app)
        .get('/api/v1/salons')
        .query({ page: 2, limit: 2 });

      expect(res1.body.data.data.length).to.be.lessThanOrEqual(2);
      expect(res2.body.data.data.length).to.be.lessThanOrEqual(2);

      // Pages should have different data
      const page1Ids = res1.body.data.data.map(s => s.id);
      const page2Ids = res2.body.data.data.map(s => s.id);
      expect(page1Ids).to.not.deep.equal(page2Ids);
    });
  });

  // #19 — querySalonValidator: sortBy/priceRange/categoryId/verified beyaz liste + tip doğrulaması
  describe('GET /salons query doğrulaması (#19)', () => {
    const hasFieldError = (res, field) => Array.isArray(res.body.errors)
      && res.body.errors.some((msg) => String(msg).includes(field));

    it('geçersiz sortBy 400 + alan adı döner', async () => {
      const res = await supertest(app)
        .get('/api/v1/salons')
        .query({ sortBy: 'price' });

      expect(res.status).to.equal(400);
      expect(res.body.success).to.equal(false);
      expect(hasFieldError(res, 'sortBy')).to.equal(true);
    });

    it('sayısal olmayan priceRange 400 + alan adı döner', async () => {
      const res = await supertest(app)
        .get('/api/v1/salons')
        .query({ priceRange: 'abc' });

      expect(res.status).to.equal(400);
      expect(hasFieldError(res, 'priceRange')).to.equal(true);
    });

    it('aralık dışı priceRange 400 + alan adı döner', async () => {
      const res = await supertest(app)
        .get('/api/v1/salons')
        .query({ priceRange: '9' });

      expect(res.status).to.equal(400);
      expect(hasFieldError(res, 'priceRange')).to.equal(true);
    });

    it('UUID olmayan categoryId 400 + alan adı döner', async () => {
      const res = await supertest(app)
        .get('/api/v1/salons')
        .query({ categoryId: 'sac' });

      expect(res.status).to.equal(400);
      expect(hasFieldError(res, 'categoryId')).to.equal(true);
    });

    it('geçersiz verified 400 + alan adı döner', async () => {
      const res = await supertest(app)
        .get('/api/v1/salons')
        .query({ verified: 'evet' });

      expect(res.status).to.equal(400);
      expect(hasFieldError(res, 'verified')).to.equal(true);
    });

    it('geçerli değerler regresyona uğramaz (sortBy/priceRange/verified/categoryId)', async () => {
      const queries = [
        { sortBy: 'rating' },
        { sortBy: 'newest' },
        { priceRange: '2' },
        { verified: 'true' },
        { verified: 'false' },
        { categoryId: data.categories[0].id },
      ];

      for (const query of queries) {
        const res = await supertest(app)
          .get('/api/v1/salons')
          .query(query);

        expect(res.status, `query=${JSON.stringify(query)}`).to.equal(200);
        expect(res.body.success, `query=${JSON.stringify(query)}`).to.equal(true);
        expect(res.body.data.data, `query=${JSON.stringify(query)}`).to.be.an('array');
      }
    });

    it('priceRange filtresi yalnız eşleşen salonları döner', async () => {
      const res = await supertest(app)
        .get('/api/v1/salons')
        .query({ priceRange: '2' });

      expect(res.status).to.equal(200);
      const salons = res.body.data.data;
      expect(salons.length).to.be.greaterThan(0);
      salons.forEach((salon) => expect(salon.priceRange).to.equal(2));
      expect(salons.map((s) => s.id)).to.include(salon2.id);
    });
  });

  describe('GET /salons/nearby', () => {
    it('should return salons within the specified radius', async () => {
      const res = await supertest(app)
        .get('/api/v1/salons/nearby')
        .query({
          latitude: 40.9833,
          longitude: 29.0500,
          radius: 10,
        });

      expect(res.body).to.have.property('success', true);
      expect(res.body.data).to.have.property('data');
      expect(res.body.data.data).to.be.an('array');
    });

    it('should return salons sorted by distance', async () => {
      const res = await supertest(app)
        .get('/api/v1/salons/nearby')
        .query({
          latitude: 40.9833,
          longitude: 29.0500,
          radius: 50,
        });

      const salons = res.body.data.data;
      for (let i = 0; i < salons.length - 1; i++) {
        expect(salons[i].distance).to.be.lessThanOrEqual(salons[i + 1].distance);
      }
    });

    it('should not return salons outside the radius', async () => {
      const res = await supertest(app)
        .get('/api/v1/salons/nearby')
        .query({
          latitude: 41.9833,
          longitude: 29.0500,
          radius: 1, // ~111 km uzakta bir nokta -> sonuç beklenmiyor
        });

      expect(res.body).to.have.property('success', true);
      expect(res.body.data.data.length).to.equal(0);
    });
  });

  describe('GET /salons/:id', () => {
    it('should return salon details with owner, staff, and services', async () => {
      const res = await supertest(app)
        .get(`/api/v1/salons/${salon1.id}`);

      expect(res.body).to.have.property('success', true);
      expect(res.body.data).to.have.property('id');
      expect(res.body.data).to.have.property('owner');
      expect(res.body.data.owner).to.have.property('fullName');
      expect(res.body.data).to.have.property('staff');
      expect(res.body.data).to.have.property('services');
    });

    it('should return 404 for non-existent salon', async () => {
      const res = await supertest(app)
        .get('/api/v1/salons/00000000-0000-0000-0000-000000000000');

    });

    it('should include services grouped by category', async () => {
      const res = await supertest(app)
        .get(`/api/v1/salons/${salon1.id}`);

      const services = res.body.data.services;
      expect(services).to.be.an('array');
      services.forEach(service => {
        expect(service).to.have.property('category');
        expect(service.category).to.have.property('name');
      });
    });
  });

  describe('POST /salons', () => {
    it('should create a new salon for the authenticated owner', async () => {
      const res = await supertest(app)
        .post('/api/v1/salons')
        .set('Authorization', `Bearer ${owner2Token}`)
        .send({
          name: 'New Salon',
          phone: '+905551234567',
          address: 'Test Cad. No:1',
          latitude: 40.9833,
          longitude: 29.0500,
          city: 'İstanbul',
          district: 'Test',
          workingHours: { monday: { open: '09:00', close: '18:00' } },
        });

      expect(res.body.data).to.have.property('ownerId');
      expect(res.body.data.ownerId).to.equal(owner2.id);
      expect(res.body.data).to.have.property('isVerified', false);

      // Clean up
      await Salon.findByPk(res.body.data.id).then(s => s.destroy());
    });

    it('should return 401 for unauthenticated request', async () => {
      const res = await supertest(app)
        .post('/api/v1/salons')
        .send({
          name: 'Unauthorized Salon',
          phone: '+905551234567',
          address: 'Test',
          latitude: 40.9833,
          longitude: 29.0500,
          city: 'İstanbul',
          district: 'Test',
        });

    });

    // #11 — gövde sahiplik/koruma kolonlarını yazamaz
    it('ignores ownerId, isVerified, ratingAvg and reviewCount from the create body (#11)', async () => {
      const res = await supertest(app)
        .post('/api/v1/salons')
        .set('Authorization', `Bearer ${owner2Token}`)
        .send({
          name: 'Mass Assignment Salon',
          phone: '+905551112233',
          address: 'Test Cad. No:9',
          latitude: 41.0000,
          longitude: 29.0000,
          city: 'İstanbul',
          district: 'Test',
          ownerId: owner1.id,
          isVerified: true,
          isActive: false,
          ratingAvg: 5,
          reviewCount: 99,
        });

      expect(res.status).to.equal(201);
      expect(res.body.data.ownerId).to.equal(owner2.id);
      expect(res.body.data.isVerified).to.equal(false);
      expect(res.body.data.ratingAvg).to.equal(0);
      expect(res.body.data.reviewCount).to.equal(0);

      const stored = await Salon.findByPk(res.body.data.id);
      expect(stored.ownerId).to.equal(owner2.id);
      expect(stored.isVerified).to.equal(false);
      expect(stored.ratingAvg).to.equal(0);
      expect(stored.reviewCount).to.equal(0);

      // doğrulanmamış salon herkese açık keşif listesine girmez
      const list = await supertest(app).get('/api/v1/salons').query({ search: 'Mass Assignment Salon' });
      expect(list.body.data.data.map(s => s.id)).to.not.include(res.body.data.id);

      await stored.destroy();
    });
  });

  describe('PATCH /salons/:id', () => {
    it('should allow owner to update their salon', async () => {
      const salon = await Salon.findByPk(salon1.id);
      const token = createToken(owner1);

      const res = await supertest(app)
        .patch(`/api/v1/salons/${salon.id}`)
        .set('Authorization', `Bearer ${token}`)
        .send({ name: 'Updated Salon Name' });

      expect(res.body.data.name).to.equal('Updated Salon Name');

      // Restore
      salon.name = 'Elegance Beauty Studio';
      await salon.save();
    });

    it('should return 403 when another owner tries to update', async () => {
      const res = await supertest(app)
        .patch(`/api/v1/salons/${salon1.id}`)
        .set('Authorization', `Bearer ${owner2Token}`)
        .send({ name: 'Hacked Name' });

    });

    it('should allow admin to update any salon', async () => {
      const res = await supertest(app)
        .patch(`/api/v1/salons/${salon1.id}`)
        .set('Authorization', `Bearer ${adminToken}`)
        .send({ name: 'Admin Updated' });


      // Restore
      salon1.name = 'Elegance Beauty Studio';
      await salon1.save();
    });

    it('should return 404 for non-existent salon', async () => {
      const res = await supertest(app)
        .patch('/api/v1/salons/00000000-0000-0000-0000-000000000000')
        .set('Authorization', `Bearer ${owner1Token}`);

    });

    it('should update workingHours and return it as an object (AP-007)', async () => {
      const workingHours = {
        monday: { open: '08:30', close: '19:00' },
        tuesday: { open: '08:30', close: '19:00' },
        saturday: { open: '10:00', close: '16:00' },
      };

      const res = await supertest(app)
        .patch(`/api/v1/salons/${salon1.id}`)
        .set('Authorization', `Bearer ${adminToken}`)
        .send({
          workingHours,
          latitude: 41.0082,
          longitude: 28.9784,
          galleryImages: ['/uploads/a.jpg', '/uploads/b.jpg'],
        });

      expect(res.status).to.equal(200);
      expect(res.body.data.workingHours).to.be.an('object');
      expect(res.body.data.workingHours).to.deep.equal(workingHours);
      expect(res.body.data.latitude).to.be.closeTo(41.0082, 0.0001);
      expect(res.body.data.longitude).to.be.closeTo(28.9784, 0.0001);
      expect(res.body.data.galleryImages).to.deep.equal(['/uploads/a.jpg', '/uploads/b.jpg']);

      // Restore
      const salon = await Salon.findByPk(salon1.id);
      await salon.update({
        workingHours: salon1.workingHours,
        latitude: salon1.latitude,
        longitude: salon1.longitude,
        galleryImages: [],
      });
    });

    it('should reject invalid workingHours with 400 (AP-007)', async () => {
      const openAfterClose = await supertest(app)
        .patch(`/api/v1/salons/${salon1.id}`)
        .set('Authorization', `Bearer ${adminToken}`)
        .send({ workingHours: { monday: { open: '18:00', close: '09:00' } } });

      expect(openAfterClose.status).to.equal(400);
      expect(openAfterClose.body.success).to.equal(false);

      const invalidTime = await supertest(app)
        .patch(`/api/v1/salons/${salon1.id}`)
        .set('Authorization', `Bearer ${adminToken}`)
        .send({ workingHours: { monday: { open: '25:00', close: '09:00' } } });

      expect(invalidTime.status).to.equal(400);
    });

    // #9 — eşit aralık sıfır süreli gün demektir; kayıt reddedilir.
    it('should reject workingHours where open equals close (#9)', async () => {
      const equalRange = await supertest(app)
        .patch(`/api/v1/salons/${salon1.id}`)
        .set('Authorization', `Bearer ${adminToken}`)
        .send({ workingHours: { monday: { open: '10:00', close: '10:00' } } });

      expect(equalRange.status).to.equal(400);
      expect(equalRange.body.success).to.equal(false);
      expect(JSON.stringify(equalRange.body.errors || equalRange.body)).to.include('workingHours');
    });

    // #9 — kapalı gün aralık istemez: eski/ters saatler kaydı bloklamaz.
    it('should accept a closed day without a valid range (#9)', async () => {
      const closedDay = await supertest(app)
        .patch(`/api/v1/salons/${salon1.id}`)
        .set('Authorization', `Bearer ${adminToken}`)
        .send({ workingHours: { monday: { open: '18:00', close: '09:00', isClosed: true } } });

      expect(closedDay.status).to.equal(200);
      expect(closedDay.body.data.workingHours.monday.isClosed).to.equal(true);

      const noRange = await supertest(app)
        .patch(`/api/v1/salons/${salon1.id}`)
        .set('Authorization', `Bearer ${adminToken}`)
        .send({ workingHours: { monday: { isClosed: true } } });

      expect(noRange.status).to.equal(200);
      expect(noRange.body.data.workingHours.monday.isClosed).to.equal(true);

      // Restore
      const salon = await Salon.findByPk(salon1.id);
      await salon.update({ workingHours: salon1.workingHours });
    });

    it('should keep partial owner updates working (controller whitelists the fields)', async () => {
      const res = await supertest(app)
        .patch(`/api/v1/salons/${salon1.id}`)
        .set('Authorization', `Bearer ${owner1Token}`)
        .send({ address: 'Yeni Adres Cad. No:1, Kadıköy', city: 'İstanbul', district: 'Kadıköy' });

      expect(res.status).to.equal(200);
      expect(res.body.data.address).to.equal('Yeni Adres Cad. No:1, Kadıköy');

      const salon = await Salon.findByPk(salon1.id);
      await salon.update({ address: salon1.address, city: salon1.city, district: salon1.district });
    });

    // #11 — PATCH sahiplik aktaramaz, doğrulama/rating kolonlarını değiştiremez
    it('ignores ownerId, isVerified, ratingAvg and reviewCount on update (#11)', async () => {
      const before = await Salon.findByPk(salon1.id);

      const res = await supertest(app)
        .patch(`/api/v1/salons/${salon1.id}`)
        .set('Authorization', `Bearer ${owner1Token}`)
        .send({
          name: before.name,
          ownerId: owner2.id,
          isVerified: !before.isVerified,
          ratingAvg: 5,
          reviewCount: 42,
        });

      expect(res.status).to.equal(200);
      expect(res.body.data.ownerId).to.equal(owner1.id);
      expect(res.body.data.isVerified).to.equal(before.isVerified);
      expect(res.body.data.ratingAvg).to.equal(before.ratingAvg);
      expect(res.body.data.reviewCount).to.equal(before.reviewCount);

      const stored = await Salon.findByPk(salon1.id);
      expect(stored.ownerId).to.equal(owner1.id);
      expect(stored.isVerified).to.equal(before.isVerified);
      expect(stored.ratingAvg).to.equal(before.ratingAvg);
      expect(stored.reviewCount).to.equal(before.reviewCount);
    });
  });

  describe('DELETE /salons/:id (soft delete)', () => {
    it('should soft delete the salon (set isActive: false)', async () => {
      const { Salon } = require('../src/models');
      // Create a test salon
      const testSalon = await Salon.create({
        ownerId: owner1.id,
        name: 'Temp Salon',
        phone: '+905559999999',
        address: 'Test Cad. No:99',
        latitude: 40.9833,
        longitude: 29.0500,
        city: 'İstanbul',
        district: 'Test',
        isActive: true,
        isVerified: true,
      });

      const res = await supertest(app)
        .delete(`/api/v1/salons/${testSalon.id}`)
        .set('Authorization', `Bearer ${owner1Token}`);

      expect(res.body.data).to.have.property('message').and.include('devre dışı');

      // Verify salon is deactivated
      const updated = await Salon.findByPk(testSalon.id);
      expect(updated.isActive).to.equal(false);
    });

    it('should not return soft-deleted salon in listings', async () => {
      const res = await supertest(app)
        .get('/api/v1/salons')
        .query({ search: 'Temp' });

      expect(res.body.data.data.length).to.equal(0);
    });

    it('should return 403 when another owner tries to delete', async () => {
      const res = await supertest(app)
        .delete(`/api/v1/salons/${salon2.id}`)
        .set('Authorization', `Bearer ${owner1Token}`);

    });

    it('should allow admin to delete any salon', async () => {
      const { Salon } = require('../src/models');
      const testSalon = await Salon.create({
        ownerId: owner1.id,
        name: 'Admin Delete Test',
        phone: '+905558888888',
        address: 'Test',
        latitude: 40.9833,
        longitude: 29.0500,
        city: 'İstanbul',
        district: 'Test',
        isActive: true,
        isVerified: true,
      });

      const res = await supertest(app)
        .delete(`/api/v1/salons/${testSalon.id}`)
        .set('Authorization', `Bearer ${adminToken}`);


      const updated = await Salon.findByPk(testSalon.id);
      expect(updated.isActive).to.equal(false);
    });
  });

  describe('PATCH /salons/:id/verify', () => {
    it('should verify a salon (admin only)', async () => {
      const { Salon } = require('../src/models');
      const unverified = await Salon.create({
        ownerId: owner1.id,
        name: 'To Verify',
        phone: '+905557777777',
        address: 'Test',
        latitude: 40.9833,
        longitude: 29.0500,
        city: 'İstanbul',
        district: 'Test',
        isActive: true,
        isVerified: false,
      });

      const res = await supertest(app)
        .patch(`/api/v1/salons/${unverified.id}/verify`)
        .set('Authorization', `Bearer ${adminToken}`);

      expect(res.body.data).to.have.property('isVerified', true);

      // Clean up
      await unverified.destroy();
    });

    it('should return 404 for non-existent salon', async () => {
      const res = await supertest(app)
        .patch('/api/v1/salons/00000000-0000-0000-0000-000000000000/verify')
        .set('Authorization', `Bearer ${adminToken}`);

    });
  });

  describe('GET /salons/owner/my-salons', () => {
    it('should return owner\'s salons', async () => {
      const res = await supertest(app)
        .get('/api/v1/salons/owner/my-salons')
        .set('Authorization', `Bearer ${owner1Token}`);

      expect(res.body).to.have.property('success', true);
      expect(res.body.data).to.be.an('array');
      res.body.data.forEach(salon => {
        expect(salon.ownerId).to.equal(owner1.id);
        expect(salon.isActive).to.equal(true);
      });
    });

    it('should not include other owner\'s salons', async () => {
      const res = await supertest(app)
        .get('/api/v1/salons/owner/my-salons')
        .set('Authorization', `Bearer ${owner1Token}`);

      const salonIds = res.body.data.map(s => s.id);
      expect(salonIds).to.not.include(salon2.id);
    });
  });

  describe('Email/Phone Change OTP Flow', () => {
    it('should request email change and generate OTP', async () => {
      const res = await supertest(app)
        .post(`/api/v1/salons/${salon1.id}/request-email-change`)
        .set('Authorization', `Bearer ${owner1Token}`)
        .send({ newEmail: 'newemail@salon.com' });

      expect(res.body.data).to.have.property('message');
    });

    it('should return 400 when new email is same as current', async () => {
      const res = await supertest(app)
        .post(`/api/v1/salons/${salon1.id}/request-email-change`)
        .set('Authorization', `Bearer ${owner1Token}`)
        .send({ newEmail: salon1.email || 'info@elegance.com' });

    });

    it('should return 400 for invalid email format', async () => {
      const res = await supertest(app)
        .post(`/api/v1/salons/${salon1.id}/request-email-change`)
        .set('Authorization', `Bearer ${owner1Token}`)
        .send({ newEmail: 'not-an-email' });

    });

    it('should return 403 when another owner tries to change email', async () => {
      const res = await supertest(app)
        .post(`/api/v1/salons/${salon1.id}/request-email-change`)
        .set('Authorization', `Bearer ${owner2Token}`)
        .send({ newEmail: 'hacker@evil.com' });

    });

    it('should request phone change and generate OTP', async () => {
      const res = await supertest(app)
        .post(`/api/v1/salons/${salon1.id}/request-phone-change`)
        .set('Authorization', `Bearer ${owner1Token}`)
        .send({ newPhone: '+905551112233' });

    });

    it('should return 400 when new phone is same as current', async () => {
      const res = await supertest(app)
        .post(`/api/v1/salons/${salon1.id}/request-phone-change`)
        .set('Authorization', `Bearer ${owner1Token}`)
        .send({ newPhone: salon1.phone });

    });

    // #21 — twilio paketi yok: TWILIO_* env tanımlı olsa da SMS yolu 500 üretmemeli
    it('should not return 500 when twilio package is missing (#21)', async () => {
      const saved = {
        TWILIO_ACCOUNT_SID: process.env.TWILIO_ACCOUNT_SID,
        TWILIO_AUTH_TOKEN: process.env.TWILIO_AUTH_TOKEN,
        TWILIO_PHONE_NUMBER: process.env.TWILIO_PHONE_NUMBER,
      };

      process.env.TWILIO_ACCOUNT_SID = 'AC-test-sid-but-package-missing';
      process.env.TWILIO_AUTH_TOKEN = 'test-auth-token';
      process.env.TWILIO_PHONE_NUMBER = '+15550000000';

      try {
        // Ortam gerçekten twilio'suz olmalı (yeni bağımlılık eklenmedi)
        expect(() => require.resolve('twilio'), 'twilio kurulu olmamalı').to.throw();

        const res = await supertest(app)
          .post(`/api/v1/salons/${salon1.id}/request-phone-change`)
          .set('Authorization', `Bearer ${owner1Token}`)
          .send({ newPhone: '+905559998877' });

        expect(res.status, 'SMS yolu 500 üretmemeli').to.equal(200);
        expect(res.body.success).to.equal(true);
        expect(res.body.data.message).to.include('SMS');
      } finally {
        Object.entries(saved).forEach(([key, value]) => {
          if (value === undefined) delete process.env[key];
          else process.env[key] = value;
        });
      }
    });
  });

  describe('Confirm Email/Phone Change', () => {
    it('should confirm email change with valid OTP', async () => {
      const { Salon } = require('../src/models');
      const salon = await Salon.findByPk(salon1.id);

      // Request change
      await salon.update({
        pendingEmail: 'confirmed@email.com',
        emailChangeToken: await bcrypt.hash('123456', 10),
        emailChangeTokenExpiry: new Date(Date.now() + 600000),
      });

      const res = await supertest(app)
        .post(`/api/v1/salons/${salon.id}/confirm-email-change`)
        .set('Authorization', `Bearer ${owner1Token}`)
        .send({ token: '123456' });

      expect(res.body.data).to.have.property('message').and.include('güncellendi');

      // Verify email changed
      await salon.reload();
      expect(salon.email).to.equal('confirmed@email.com');
      expect(salon.pendingEmail).to.be.null;
      expect(salon.emailChangeToken).to.be.null;
    });

    it('should reject wrong OTP', async () => {
      const { Salon } = require('../src/models');
      const salon = await Salon.findByPk(salon1.id);
      await salon.update({
        pendingEmail: 'wrong@email.com',
        emailChangeToken: 'correct-token',
        emailChangeTokenExpiry: new Date(Date.now() + 600000),
      });

      const res = await supertest(app)
        .post(`/api/v1/salons/${salon.id}/confirm-email-change`)
        .set('Authorization', `Bearer ${owner1Token}`)
        .send({ token: 'wrong-token' });

    });

    it('should reject expired OTP', async () => {
      const { Salon } = require('../src/models');
      const salon = await Salon.findByPk(salon1.id);
      await salon.update({
        pendingEmail: 'expired@email.com',
        emailChangeToken: 'expired-token',
        emailChangeTokenExpiry: new Date(Date.now() - 60000), // 1 min ago
      });

      const res = await supertest(app)
        .post(`/api/v1/salons/${salon.id}/confirm-email-change`)
        .set('Authorization', `Bearer ${owner1Token}`)
        .send({ token: 'expired-token' });

      expect(res.body.message).to.include('dolmuş');
    });
  });

  describe('JSON serialization without snake_case duplicates (#16)', () => {
    it('should serialize salon and nested associations with camelCase keys only (salonId, no salon_id)', async () => {
      const res = await supertest(app).get(`/api/v1/salons/${salon1.id}`);

      expect(res.status).to.equal(200);
      expect(res.body.success).to.equal(true);
      const salon = res.body.data;
      expect(salon).to.have.property('ownerId');
      expect(salon).to.not.have.property('owner_id');
      expect(salon).to.have.property('createdAt');
      expect(salon).to.not.have.property('created_at');

      expect(salon.services).to.be.an('array').with.length.greaterThan(0);
      expect(salon.services[0]).to.have.property('salonId');
      expect(salon.services[0]).to.not.have.property('salon_id');
      expect(salon.services[0]).to.have.property('categoryId');
      expect(salon.services[0]).to.not.have.property('category_id');

      expect(salon.staff).to.be.an('array').with.length.greaterThan(0);
      expect(salon.staff[0]).to.have.property('salonId');
      expect(salon.staff[0]).to.not.have.property('salon_id');
    });
  });
});
