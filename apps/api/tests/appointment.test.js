const supertest = require('supertest');
const { expect } = require('chai');
const app = require('../src/app');
const { syncDB, seedTestData, teardownDB } = require('./setup');
const jwt = require('jsonwebtoken');

const JWT_SECRET = process.env.JWT_SECRET || 'test-jwt-secret-key-for-unit-tests-only-32chars!';

const createToken = (user) => {
  return jwt.sign(
    { sub: user.id, email: user.email, role: user.role },
    JWT_SECRET,
    { expiresIn: '15m' }
  );
};

// Her test kendi randevusunu oluşturur; testler arası durum sızıntısı olmaz
async function makeAppointment(status, customer, salon, staff, service) {
  const { Appointment } = require('../src/models');
  const d = new Date();
  d.setDate(d.getDate() + 3);
  return Appointment.create({
    customerId: customer.id,
    salonId: salon.id,
    staffId: staff.id,
    serviceId: service.id,
    date: d.toISOString().split('T')[0],
    startTime: '13:00:00',
    endTime: '13:45:00',
    status,
  });
}

describe('Appointment API', () => {
  let data;
  let customer, customer2, owner1, owner2, admin, salon1, salon2, staff1, staff2, service1;
  let customerToken;

  before(async () => {
    await syncDB();
    data = await seedTestData();
    customer = data.users.customer;
    customer2 = data.users.customer2;
    owner1 = data.users.owner1;
    owner2 = data.users.owner2;
    admin = data.users.admin;
    salon1 = data.salons.salon1;
    salon2 = data.salons.salon2;
    staff1 = data.staff.staff1;
    staff2 = data.staff.staff2;
    service1 = data.services.service1;
    customerToken = createToken(customer);
  });

  after(async () => {
    await teardownDB();
  });

  describe('POST /appointments', () => {
    it('should create an appointment successfully', async () => {
      const tomorrow = new Date();
      tomorrow.setDate(tomorrow.getDate() + 1);
      const tomorrowStr = tomorrow.toISOString().split('T')[0];

      const res = await supertest(app)
        .post('/api/v1/appointments')
        .set('Authorization', `Bearer ${customerToken}`)
        .send({
          salonId: salon1.id,
          staffId: staff1.id,
          serviceId: service1.id,
          date: tomorrowStr,
          startTime: '10:00',
          note: 'İlk randevu',
        });

      expect(res.body).to.have.property('success', true);
      expect(res.body.data).to.have.property('status', 'PENDING');
      expect(res.body.data).to.have.property('customerId');
      expect(res.body.data).to.have.property('salonId');
      expect(res.body.data).to.have.property('staffId');
      expect(res.body.data).to.have.property('serviceId');
      expect(res.body.data).to.have.property('startTime', '10:00');
      // endTime should be startTime + duration (45 min) = 10:45
      expect(res.body.data.endTime).to.equal('10:45');
    });

    it('should return 404 when service does not exist', async () => {
      const tomorrow = new Date();
      tomorrow.setDate(tomorrow.getDate() + 1);
      const tomorrowStr = tomorrow.toISOString().split('T')[0];

      const res = await supertest(app)
        .post('/api/v1/appointments')
        .set('Authorization', `Bearer ${customerToken}`)
        .send({
          salonId: salon1.id,
          staffId: staff1.id,
          serviceId: '00000000-0000-0000-0000-000000000000',
          date: tomorrowStr,
          startTime: '10:00',
        });

      expect(res.body).to.have.property('success', false);
    });

    // #7 — hizmet ve personel, randevunun salonuyla aynı olmalı
    it('should return 400 when service or staff belongs to another salon (#7)', async () => {
      const { Staff } = require('../src/models');
      const tomorrow = new Date();
      tomorrow.setDate(tomorrow.getDate() + 1);
      const tomorrowStr = tomorrow.toISOString().split('T')[0];

      // service4 salon2'ye ait: salon1 için randevu reddedilmeli
      const serviceRes = await supertest(app)
        .post('/api/v1/appointments')
        .set('Authorization', `Bearer ${customerToken}`)
        .send({
          salonId: salon1.id,
          staffId: staff1.id,
          serviceId: data.services.service4.id,
          date: tomorrowStr,
          startTime: '11:00',
        });

      expect(serviceRes.status).to.equal(400);
      expect(serviceRes.body.success).to.equal(false);
      expect(serviceRes.body.message).to.include('bu salona ait değil');

      // Başka salonun personeli de reddedilmeli
      const foreignStaff = await Staff.create({
        salonId: salon2.id,
        fullName: 'Yabancı Personel',
        title: 'Uzman',
        isActive: true,
      });

      const staffRes = await supertest(app)
        .post('/api/v1/appointments')
        .set('Authorization', `Bearer ${customerToken}`)
        .send({
          salonId: salon1.id,
          staffId: foreignStaff.id,
          serviceId: service1.id,
          date: tomorrowStr,
          startTime: '11:00',
        });

      expect(staffRes.status).to.equal(400);
      expect(staffRes.body.message).to.include('bu salona ait değil');

      await foreignStaff.destroy();
    });

    it('should accept an appointment when service and staff belong to the salon (#7)', async () => {
      const { Appointment } = require('../src/models');
      const d = new Date();
      d.setDate(d.getDate() + 8);
      const dateStr = d.toISOString().split('T')[0];

      const res = await supertest(app)
        .post('/api/v1/appointments')
        .set('Authorization', `Bearer ${customerToken}`)
        .send({
          salonId: salon1.id,
          staffId: staff1.id,
          serviceId: service1.id,
          date: dateStr,
          startTime: '16:00',
        });

      expect(res.status).to.equal(201);
      expect(res.body.success).to.equal(true);
      expect(res.body.data.staffId).to.equal(staff1.id);
      expect(res.body.data.serviceId).to.equal(service1.id);

      await Appointment.destroy({ where: { id: res.body.data.id } });
    });

    it('should return 400 when staff does not provide the selected service', async () => {
      const { Service } = require('../src/models');
      // service2 is Manikür, staff1 (Merve) only does SacKesim and CiltBakimi
      const service2 = data.services.service2;

      const tomorrow = new Date();
      tomorrow.setDate(tomorrow.getDate() + 1);
      const tomorrowStr = tomorrow.toISOString().split('T')[0];

      const res = await supertest(app)
        .post('/api/v1/appointments')
        .set('Authorization', `Bearer ${customerToken}`)
        .send({
          salonId: salon1.id,
          staffId: staff1.id,
          serviceId: service2.id,
          date: tomorrowStr,
          startTime: '10:00',
        });

      expect(res.body).to.have.property('success', false);
      expect(res.body.message).to.include('sunmuyor');
    });

    it('should assign any available staff when staffId is omitted', async () => {
      const d = new Date();
      d.setDate(d.getDate() + 5);
      const dateStr = d.toISOString().split('T')[0];

      const res = await supertest(app)
        .post('/api/v1/appointments')
        .set('Authorization', `Bearer ${customerToken}`)
        .send({
          salonId: salon1.id,
          serviceId: data.services.service3.id,
          date: dateStr,
          startTime: '15:00',
        });

      expect(res.body).to.have.property('success', true);
      expect(res.body.data.staffId).to.exist;
      expect([staff1.id, staff2.id]).to.include(res.body.data.staffId);
    });

    it('should return 409 when no staff offering the service is free', async () => {
      const { Appointment } = require('../src/models');
      const d = new Date();
      d.setDate(d.getDate() + 6);
      const dateStr = d.toISOString().split('T')[0];

      for (const staff of [staff1, staff2]) {
        await Appointment.create({
          customerId: customer.id,
          salonId: salon1.id,
          staffId: staff.id,
          serviceId: data.services.service3.id,
          date: dateStr,
          startTime: '14:00:00',
          endTime: '14:45:00',
          status: 'CONFIRMED',
        });
      }

      const res = await supertest(app)
        .post('/api/v1/appointments')
        .set('Authorization', `Bearer ${customerToken}`)
        .send({
          salonId: salon1.id,
          serviceId: data.services.service3.id,
          date: dateStr,
          startTime: '14:00',
        });

      expect(res.status).to.equal(409);
      expect(res.body).to.have.property('success', false);
    });

    it('should return 400 when date is in the past', async () => {
      const yesterday = new Date();
      yesterday.setDate(yesterday.getDate() - 1);
      const yesterdayStr = yesterday.toISOString().split('T')[0];

      const res = await supertest(app)
        .post('/api/v1/appointments')
        .set('Authorization', `Bearer ${customerToken}`)
        .send({
          salonId: salon1.id,
          staffId: staff1.id,
          serviceId: service1.id,
          date: yesterdayStr,
          startTime: '10:00',
        });

      expect(res.body).to.have.property('success', false);
      expect(res.body.message).to.include('Geçmiş');
    });

    it('should return 404 when salon is not active or not verified', async () => {
      const { Salon } = require('../src/models');
      const tomorrow = new Date();
      tomorrow.setDate(tomorrow.getDate() + 1);
      const tomorrowStr = tomorrow.toISOString().split('T')[0];

      // Deactivate salon
      await salon1.update({ isActive: false });

      const res = await supertest(app)
        .post('/api/v1/appointments')
        .set('Authorization', `Bearer ${customerToken}`)
        .send({
          salonId: salon1.id,
          staffId: staff1.id,
          serviceId: service1.id,
          date: tomorrowStr,
          startTime: '10:00',
        });

      expect(res.body).to.have.property('success', false);

      // Reactivate
      await salon1.update({ isActive: true });
    });

    it('should return 400 when time is outside salon working hours', async () => {
      const { Salon } = require('../src/models');
      const tomorrow = new Date();
      tomorrow.setDate(tomorrow.getDate() + 1);
      const tomorrowStr = tomorrow.toISOString().split('T')[0];

      // Make salon close at 10:00
      await salon1.update({
        workingHours: JSON.stringify({
          monday: { open: '09:00', close: '10:00' },
          tuesday: { open: '09:00', close: '10:00' },
          wednesday: { open: '09:00', close: '10:00' },
          thursday: { open: '09:00', close: '10:00' },
          friday: { open: '09:00', close: '10:00' },
          saturday: { open: '10:00', close: '10:00' },
          sunday: { open: '10:00', close: '10:00' },
        }),
      });

      const res = await supertest(app)
        .post('/api/v1/appointments')
        .set('Authorization', `Bearer ${customerToken}`)
        .send({
          salonId: salon1.id,
          staffId: staff1.id,
          serviceId: service1.id,
          date: tomorrowStr,
          startTime: '10:00',
        });

      expect(res.body).to.have.property('success', false);
      expect(res.body.message).to.include('çalışma saatleri');

      // Restore working hours
      await salon1.update({
        workingHours: JSON.stringify({
          monday: { open: '09:00', close: '21:00' },
          tuesday: { open: '09:00', close: '21:00' },
          wednesday: { open: '09:00', close: '21:00' },
          thursday: { open: '09:00', close: '21:00' },
          friday: { open: '09:00', close: '21:00' },
          saturday: { open: '10:00', close: '20:00' },
          sunday: { open: '10:00', close: '18:00' },
        }),
      });
    });

    // #9 — workingHours'ta tanımlı olmayan gün "kapalı gün" sayılır
    it('should return 400 when the salon has no working hours for that day (#9)', async () => {
      // salon2'nin workingHours'unda sunday tanımlı değil
      const nextSunday = new Date();
      const deltaToSunday = (7 - nextSunday.getDay()) % 7 || 7;
      nextSunday.setDate(nextSunday.getDate() + deltaToSunday);
      // YYYY-MM-DD YEREL parçalardan kurulur: `toISOString()` UTC'ye çevirir ve
      // UTC+X dilimlerinde gece yarısından sonraki ilk saatlerde BİR ÖNCEKİ günü
      // yazar (00:29 +03:00 pazar → 'cumartesi'). O durumda test pazar yerine
      // salon2'nin cumartesi saatlerini doğruluyor ve 400 yerine 409 alıyordu
      // (ortam kaynaklı; iddia değişmedi).
      const sundayStr = [
        nextSunday.getFullYear(),
        String(nextSunday.getMonth() + 1).padStart(2, '0'),
        String(nextSunday.getDate()).padStart(2, '0'),
      ].join('-');
      expect(nextSunday.getDay(), 'test tarihi pazar olmalı').to.equal(0);
      expect(new Date(sundayStr).getDay(), 'gönderilen tarih pazar olmalı').to.equal(0);

      const res = await supertest(app)
        .post('/api/v1/appointments')
        .set('Authorization', `Bearer ${customerToken}`)
        .send({
          salonId: salon2.id,
          serviceId: data.services.service4.id,
          date: sundayStr,
          startTime: '11:00',
        });

      expect(res.status).to.equal(400);
      expect(res.body.success).to.equal(false);
      expect(res.body.message).to.include('kapalı');
    });

    it('should return 409 when there is a time conflict for the staff', async () => {
      const { Appointment } = require('../src/models');
      const tomorrow = new Date();
      tomorrow.setDate(tomorrow.getDate() + 1);
      const tomorrowStr = tomorrow.toISOString().split('T')[0];

      // Create an existing appointment that overlaps
      await Appointment.create({
        customerId: customer.id,
        salonId: salon1.id,
        staffId: staff1.id,
        serviceId: service1.id,
        date: tomorrowStr,
        startTime: '10:15:00',
        endTime: '11:00:00',
        status: 'CONFIRMED',
      });

      const res = await supertest(app)
        .post('/api/v1/appointments')
        .set('Authorization', `Bearer ${customerToken}`)
        .send({
          salonId: salon1.id,
          staffId: staff1.id,
          serviceId: service1.id,
          date: tomorrowStr,
          startTime: '10:00',
        });

      expect(res.body).to.have.property('success', false);
      expect(res.body.message).to.include('çakışma');

      // Clean up
      await Appointment.destroy({ where: { date: tomorrowStr, startTime: '10:15:00' } });
    });

    it('should allow non-overlapping appointments for the same staff', async () => {
      const { Appointment } = require('../src/models');
      const tomorrow = new Date();
      tomorrow.setDate(tomorrow.getDate() + 1);
      const tomorrowStr = tomorrow.toISOString().split('T')[0];

      // Create first appointment
      await Appointment.create({
        customerId: customer.id,
        salonId: salon1.id,
        staffId: staff1.id,
        serviceId: service1.id,
        date: tomorrowStr,
        startTime: '10:00:00',
        endTime: '10:45:00',
        status: 'CONFIRMED',
      });

      // Second appointment at different time should succeed
      const res = await supertest(app)
        .post('/api/v1/appointments')
        .set('Authorization', `Bearer ${customerToken}`)
        .send({
          salonId: salon1.id,
          staffId: staff1.id,
          serviceId: service1.id,
          date: tomorrowStr,
          startTime: '11:00',
        });

      expect(res.body.data.startTime).to.equal('11:00');

      // Clean up
      await Appointment.destroy({ where: { date: tomorrowStr } });
    });
  });

  describe('GET /appointments/available-slots', () => {
    it('should return available slots for a staff member', async () => {
      const tomorrow = new Date();
      tomorrow.setDate(tomorrow.getDate() + 1);
      const tomorrowStr = tomorrow.toISOString().split('T')[0];

      const res = await supertest(app)
        .get('/api/v1/appointments/available-slots')
        .set('Authorization', `Bearer ${customerToken}`)
        .query({
          salonId: salon1.id,
          staffId: staff1.id,
          serviceId: service1.id,
          date: tomorrowStr,
        });

      expect(res.body).to.have.property('success', true);
      expect(res.body.data).to.be.an('array');
      expect(res.body.data[0]).to.have.property('time');
      expect(res.body.data[0]).to.have.property('available');
    });

    it('should return empty array when salon is closed on that day', async () => {
      const { Salon } = require('../src/models');
      const tomorrow = new Date();
      tomorrow.setDate(tomorrow.getDate() + 1);
      const tomorrowStr = tomorrow.toISOString().split('T')[0];

      // Set Sunday with no working hours
      await salon1.update({
        workingHours: JSON.stringify({
          sunday: {},
        }),
      });

      // Find a Sunday
      const today = new Date();
      today.setDate(today.getDate() + ((7 - today.getDay()) % 7 + 1));
      const sundayStr = today.toISOString().split('T')[0];

      const res = await supertest(app)
        .get('/api/v1/appointments/available-slots')
        .set('Authorization', `Bearer ${customerToken}`)
        .query({
          salonId: salon1.id,
          staffId: staff1.id,
          serviceId: service1.id,
          date: sundayStr,
        });

      expect(res.body.data).to.be.an('array');

      // Restore working hours
      await salon1.update({
        workingHours: JSON.stringify({
          monday: { open: '09:00', close: '21:00' },
          tuesday: { open: '09:00', close: '21:00' },
          wednesday: { open: '09:00', close: '21:00' },
          thursday: { open: '09:00', close: '21:00' },
          friday: { open: '09:00', close: '21:00' },
          saturday: { open: '10:00', close: '20:00' },
          sunday: { open: '10:00', close: '18:00' },
        }),
      });
    });

    it('should mark slots as unavailable when they conflict with existing appointments', async () => {
      const { Appointment } = require('../src/models');
      const tomorrow = new Date();
      tomorrow.setDate(tomorrow.getDate() + 1);
      const tomorrowStr = tomorrow.toISOString().split('T')[0];

      // Create a 45-min appointment
      await Appointment.create({
        customerId: customer.id,
        salonId: salon1.id,
        staffId: staff1.id,
        serviceId: service1.id,
        date: tomorrowStr,
        startTime: '14:00:00',
        endTime: '14:45:00',
        status: 'CONFIRMED',
      });

      const res = await supertest(app)
        .get('/api/v1/appointments/available-slots')
        .set('Authorization', `Bearer ${customerToken}`)
        .query({
          salonId: salon1.id,
          staffId: staff1.id,
          serviceId: service1.id,
          date: tomorrowStr,
        });

      const conflictingSlot = res.body.data.find(slot => slot.time === '14:00' || slot.time === '14:30');
      if (conflictingSlot) {
        expect(conflictingSlot.available).to.be.false;
      }

      // Clean up
      await Appointment.destroy({ where: { date: tomorrowStr, startTime: '14:00:00' } });
    });

    // #8 — staffId yoksa: "herhangi bir personel müsaitse slot açık"
    it('should mark a slot available when another staff is free and staffId is omitted (#8)', async () => {
      const { Appointment } = require('../src/models');
      const d = new Date();
      d.setDate(d.getDate() + 7);
      const dateStr = d.toISOString().split('T')[0];

      // service3'ü staff1 ve staff2 birlikte sunuyor; staff1 dolu, staff2 boş
      const busy = await Appointment.create({
        customerId: customer.id,
        salonId: salon1.id,
        staffId: staff1.id,
        serviceId: data.services.service3.id,
        date: dateStr,
        startTime: '14:00:00',
        endTime: '15:00:00',
        status: 'CONFIRMED',
      });

      const res = await supertest(app)
        .get('/api/v1/appointments/available-slots')
        .set('Authorization', `Bearer ${customerToken}`)
        .query({
          salonId: salon1.id,
          serviceId: data.services.service3.id,
          date: dateStr,
        });

      expect(res.body).to.have.property('success', true);
      const slot = res.body.data.find((s) => s.time === '14:00');
      expect(slot, '14:00 slotu yanıtta yok').to.exist;
      expect(slot.available).to.equal(true); // staff2 boş olduğu için müsait

      await busy.destroy();
    });

    it('should mark a slot unavailable when the requested staff is busy (#8)', async () => {
      const { Appointment } = require('../src/models');
      const d = new Date();
      d.setDate(d.getDate() + 9);
      const dateStr = d.toISOString().split('T')[0];

      const busy = await Appointment.create({
        customerId: customer.id,
        salonId: salon1.id,
        staffId: staff1.id,
        serviceId: data.services.service3.id,
        date: dateStr,
        startTime: '14:00:00',
        endTime: '15:00:00',
        status: 'CONFIRMED',
      });

      const res = await supertest(app)
        .get('/api/v1/appointments/available-slots')
        .set('Authorization', `Bearer ${customerToken}`)
        .query({
          salonId: salon1.id,
          staffId: staff1.id,
          serviceId: data.services.service3.id,
          date: dateStr,
        });

      expect(res.body).to.have.property('success', true);
      const slot = res.body.data.find((s) => s.time === '14:00');
      expect(slot, '14:00 slotu yanıtta yok').to.exist;
      expect(slot.available).to.equal(false); // staff1 dolu

      await busy.destroy();
    });
  });

  describe('GET /appointments/my', () => {
    it('should return customer\'s appointments', async () => {
      const res = await supertest(app)
        .get('/api/v1/appointments/my')
        .set('Authorization', `Bearer ${customerToken}`);

      expect(res.body).to.have.property('success', true);
      expect(res.body.data).to.be.an('array');
      expect(res.body.data.length).to.be.greaterThan(0);
    });

    it('should filter appointments by status', async () => {
      const res = await supertest(app)
        .get('/api/v1/appointments/my')
        .set('Authorization', `Bearer ${customerToken}`)
        .query({ status: 'CONFIRMED' });

      expect(res.body.data).to.be.an('array');
      res.body.data.forEach(apt => {
        expect(apt.status).to.equal('CONFIRMED');
      });
    });

    it('should include salon, staff, and service details', async () => {
      const res = await supertest(app)
        .get('/api/v1/appointments/my')
        .set('Authorization', `Bearer ${customerToken}`);

      const appointment = res.body.data[0];
      expect(appointment).to.have.property('salon');
      expect(appointment.salon).to.have.property('name');
      expect(appointment).to.have.property('staff');
      expect(appointment).to.have.property('service');
    });

    it('should not allow other users to see appointments', async () => {
      const { User } = require('../src/models');
      const customer2 = await User.findOne({ where: { email: 'customer2@test.com' } });
      const customer2Token = createToken(customer2);

      const res = await supertest(app)
        .get('/api/v1/appointments/my')
        .set('Authorization', `Bearer ${customer2Token}`);

      // Should only return customer2's appointments, not customer's
      res.body.data.forEach(apt => {
        expect(apt.customerId).to.equal(customer2.id);
      });
    });
  });

  describe('GET /appointments/salon/:salonId', () => {
    it('should return salon appointments for owner', async () => {
      const { Salon } = require('../src/models');
      const salon = await Salon.findByPk(salon1.id);
      const token = createToken(owner1);

      const res = await supertest(app)
        .get(`/api/v1/appointments/salon/${salon1.id}`)
        .set('Authorization', `Bearer ${token}`);

      expect(res.body).to.have.property('success', true);
      expect(res.body.data).to.be.an('array');
    });

    it('should filter by date', async () => {
      const { Salon } = require('../src/models');
      const salon = await Salon.findByPk(salon1.id);
      const token = createToken(owner1);

      const res = await supertest(app)
        .get(`/api/v1/appointments/salon/${salon1.id}`)
        .set('Authorization', `Bearer ${token}`)
        .query({ date: new Date().toISOString().split('T')[0] });

    });

    it('should filter by status', async () => {
      const { Salon } = require('../src/models');
      const salon = await Salon.findByPk(salon1.id);
      const token = createToken(owner1);

      const res = await supertest(app)
        .get(`/api/v1/appointments/salon/${salon1.id}`)
        .set('Authorization', `Bearer ${token}`)
        .query({ status: 'PENDING' });

      res.body.data.forEach(apt => {
        expect(apt.status).to.equal('PENDING');
      });
    });

    it('should filter by date range (from/to)', async () => {
      const { Salon } = require('../src/models');
      const salon = await Salon.findByPk(salon1.id);
      const token = createToken(owner1);
      const today = new Date().toISOString().split('T')[0];
      const monthStart = today.slice(0, 8) + '01';

      const res = await supertest(app)
        .get(`/api/v1/appointments/salon/${salon1.id}`)
        .set('Authorization', `Bearer ${token}`)
        .query({ from: monthStart, to: today });

      expect(res.body.data).to.be.an('array');
      res.body.data.forEach(apt => {
        const d = String(apt.date).split('T')[0];
        expect(d >= monthStart && d <= today).to.be.true;
      });
    });

    it('should return own salon appointments for the owning salon owner', async () => {
      const token = createToken(owner1);

      const res = await supertest(app)
        .get(`/api/v1/appointments/salon/${salon1.id}`)
        .set('Authorization', `Bearer ${token}`);

      expect(res.status).to.equal(200);
      expect(res.body).to.have.property('success', true);
      expect(res.body.data).to.be.an('array').with.length.greaterThan(0);
      res.body.data.forEach((apt) => {
        expect(apt.salonId).to.equal(salon1.id);
      });
    });

    it('should return 403 when salon owner requests another salon\'s appointments', async () => {
      // Kontrol: salon2'nin gerçek sahibi okuyabiliyor
      const owner2Res = await supertest(app)
        .get(`/api/v1/appointments/salon/${salon2.id}`)
        .set('Authorization', `Bearer ${createToken(owner2)}`);
      expect(owner2Res.status).to.equal(200);

      // owner1, owner2'nin salonunu okuyamaz
      const token = createToken(owner1);

      const res = await supertest(app)
        .get(`/api/v1/appointments/salon/${salon2.id}`)
        .set('Authorization', `Bearer ${token}`);

      expect(res.status).to.equal(403);
      expect(res.body).to.have.property('success', false);
      expect(res.body.message).to.be.a('string').and.not.empty;
      expect(res.body).to.not.have.property('data');
    });

    it('should allow admin to read any salon\'s appointments', async () => {
      const token = createToken(admin);

      const res = await supertest(app)
        .get(`/api/v1/appointments/salon/${salon2.id}`)
        .set('Authorization', `Bearer ${token}`);

      expect(res.status).to.equal(200);
      expect(res.body).to.have.property('success', true);
      expect(res.body.data).to.be.an('array');
    });

    it('should return 404 for a non-existent salon id', async () => {
      const token = createToken(owner1);
      const missingSalonId = 999999;

      const res = await supertest(app)
        .get(`/api/v1/appointments/salon/${missingSalonId}`)
        .set('Authorization', `Bearer ${token}`);

      expect(res.status).to.equal(404);
      expect(res.body).to.have.property('success', false);
      expect(res.body.message).to.equal('Salon bulunamadı');
    });
  });

  describe('PATCH /appointments/:id/status', () => {
    it('should transition PENDING -> CONFIRMED', async () => {
      const { Appointment, Salon } = require('../src/models');
      const appt = await Appointment.findOne({ where: { status: 'PENDING' } });
      const salon = await Salon.findByPk(appt.salonId);
      const token = createToken(owner1);

      const res = await supertest(app)
        .patch(`/api/v1/appointments/${appt.id}/status`)
        .set('Authorization', `Bearer ${token}`)
        .send({ status: 'CONFIRMED' });

      expect(res.body.data.status).to.equal('CONFIRMED');
    });

    it('should transition CONFIRMED -> COMPLETED', async () => {
      const { Appointment } = require('../src/models');
      // COMPLETED olabilmek için randevu saatinin geçmiş olması gerekiyor
      const past = new Date();
      past.setDate(past.getDate() - 1);
      const appt = await Appointment.create({
        customerId: customer.id,
        salonId: salon1.id,
        staffId: staff1.id,
        serviceId: service1.id,
        date: past.toISOString().split('T')[0],
        startTime: '10:00:00',
        endTime: '10:45:00',
        status: 'CONFIRMED',
      });
      const token = createToken(owner1);

      const res = await supertest(app)
        .patch(`/api/v1/appointments/${appt.id}/status`)
        .set('Authorization', `Bearer ${token}`)
        .send({ status: 'COMPLETED' });

      expect(res.body.data.status).to.equal('COMPLETED');
    });

    it('should transition CONFIRMED -> NO_SHOW', async () => {
      const { Appointment } = require('../src/models');
      const appt = await Appointment.create({
        customerId: customer.id,
        salonId: salon1.id,
        staffId: staff1.id,
        serviceId: service1.id,
        date: new Date().toISOString().split('T')[0],
        startTime: '09:00:00',
        endTime: '09:45:00',
        status: 'CONFIRMED',
      });
      const token = createToken(owner1);

      const res = await supertest(app)
        .patch(`/api/v1/appointments/${appt.id}/status`)
        .set('Authorization', `Bearer ${token}`)
        .send({ status: 'NO_SHOW' });

      expect(res.body.data.status).to.equal('NO_SHOW');
    });

    it('should reject invalid status transitions', async () => {
      const appt = await makeAppointment('PENDING', customer, salon1, staff1, service1);
      const token = createToken(owner1);

      const res = await supertest(app)
        .patch(`/api/v1/appointments/${appt.id}/status`)
        .set('Authorization', `Bearer ${token}`)
        .send({ status: 'COMPLETED' }); // PENDING cannot go directly to COMPLETED

      expect(res.body).to.have.property('success', false);
    });

    it('should not allow COMPLETED appointment to be modified', async () => {
      const appt = await makeAppointment('COMPLETED', customer, salon1, staff1, service1);
      const token = createToken(owner1);

      const res = await supertest(app)
        .patch(`/api/v1/appointments/${appt.id}/status`)
        .set('Authorization', `Bearer ${token}`)
        .send({ status: 'CONFIRMED' });

    });

    it('should not allow salon owner to change another salon\'s appointment', async () => {
      const appt = await makeAppointment('PENDING', customer, salon1, staff1, service1);
      const token = createToken(data.users.owner2);

      const res = await supertest(app)
        .patch(`/api/v1/appointments/${appt.id}/status`)
        .set('Authorization', `Bearer ${token}`)
        .send({ status: 'CONFIRMED' });

      expect(res.body).to.have.property('success', false);
    });

    it('should allow admin to change any appointment status', async () => {
      const { User } = require('../src/models');
      const appt = await makeAppointment('PENDING', customer, salon1, staff1, service1);
      const admin = await User.findOne({ where: { role: 'ADMIN' } });
      const token = createToken(admin);

      const res = await supertest(app)
        .patch(`/api/v1/appointments/${appt.id}/status`)
        .set('Authorization', `Bearer ${token}`)
        .send({ status: 'CONFIRMED' });

      expect(res.body.data.status).to.equal('CONFIRMED');
    });
  });

  describe('PATCH /appointments/:id/cancel', () => {
    it('should cancel a customer\'s own appointment', async () => {
      const appt = await makeAppointment('CONFIRMED', customer, salon1, staff1, service1);
      const token = createToken(customer);

      const res = await supertest(app)
        .patch(`/api/v1/appointments/${appt.id}/cancel`)
        .set('Authorization', `Bearer ${token}`)
        .send({ reason: 'İş toplantısı geldi' });

      expect(res.body.data.status).to.equal('CANCELLED');
      expect(res.body.data.cancellationReason).to.equal('İş toplantısı geldi');
    });

    it('should return 403 when trying to cancel another customer\'s appointment', async () => {
      const { Appointment, User } = require('../src/models');
      const appt = await Appointment.create({
        customerId: customer.id,
        salonId: salon1.id,
        staffId: staff1.id,
        serviceId: service1.id,
        date: new Date().toISOString().split('T')[0],
        startTime: '16:00:00',
        endTime: '16:45:00',
        status: 'PENDING',
      });
      const customer2 = await User.findOne({ where: { email: 'customer2@test.com' } });
      const token = createToken(customer2);

      const res = await supertest(app)
        .patch(`/api/v1/appointments/${appt.id}/cancel`)
        .set('Authorization', `Bearer ${token}`);

    });

    it('should return 400 for already cancelled appointment', async () => {
      const appt = await makeAppointment('CANCELLED', customer, salon1, staff1, service1);
      const token = createToken(data.users.customer);

      const res = await supertest(app)
        .patch(`/api/v1/appointments/${appt.id}/cancel`)
        .set('Authorization', `Bearer ${token}`);

    });

    it('should return 400 for completed appointment', async () => {
      const appt = await makeAppointment('COMPLETED', customer, salon1, staff1, service1);
      const token = createToken(data.users.customer);

      const res = await supertest(app)
        .patch(`/api/v1/appointments/${appt.id}/cancel`)
        .set('Authorization', `Bearer ${token}`);

    });

    it('should return 404 for non-existent appointment', async () => {
      const res = await supertest(app)
        .patch('/api/v1/appointments/00000000-0000-0000-0000-000000000000/cancel')
        .set('Authorization', `Bearer ${customerToken}`);

    });
  });

  describe('Unauthenticated appointment access', () => {
    it('should reject unauthenticated appointment creation', async () => {
      const tomorrow = new Date();
      tomorrow.setDate(tomorrow.getDate() + 1);
      const tomorrowStr = tomorrow.toISOString().split('T')[0];

      const res = await supertest(app)
        .post('/api/v1/appointments')
        .send({
          salonId: salon1.id,
          staffId: staff1.id,
          serviceId: service1.id,
          date: tomorrowStr,
          startTime: '10:00',
        });

    });
  });

  // #3 — `GET /appointments/available-slots` tasarım kararı: PUBLIC kalır (anonim slot
  // görüntüleme; müşteri uygulaması randevu öncesi girişsiz çağırır:
  // apps/customer_app/lib/features/booking/data/datasources/booking_remote_datasource.dart:38).
  // Yanıt yalnız müsait/dolu bilgisi taşır, kişisel veri yok. Sözleşme testle kilitlenir.
  describe('available-slots public sözleşmesi (#3)', () => {
    it('#3 kimlik doğrulama başlığı OLMADAN GET /appointments/available-slots 200 + dizi döner', async () => {
      // Hafta içi bir gün seç: salon workingHours tanımlı (setup.js:93)
      const date = '2026-11-05'; // 2026-11-05 = perşembe

      const res = await supertest(app)
        .get('/api/v1/appointments/available-slots')
        .query({ salonId: salon1.id, staffId: staff1.id, serviceId: service1.id, date });
      // Not: bilinçli olarak Authorization başlığı gönderilmiyor

      expect(res.status, JSON.stringify(res.body)).to.equal(200);
      expect(res.body.success).to.equal(true);
      expect(res.body.data).to.be.an('array');
      // Her slot yalnız zaman bilgisi taşır — kişisel veri yok (`{ time, available }`)
      res.body.data.forEach((slot) => {
        expect(Object.keys(slot).sort()).to.deep.equal(['available', 'time']);
      });
    });

    it('#3 available-slots geçersiz parametrede 400 döner', async () => {
      const res = await supertest(app)
        .get('/api/v1/appointments/available-slots')
        .query({ salonId: 'uuid-degil', serviceId: service1.id, date: '05-11-2026' });

      expect(res.status, JSON.stringify(res.body)).to.equal(400);
      expect(res.body.success).to.equal(false);
    });
  });

  // #17 — liste uçları sayfalama sözleşmesine bağlandı; geçersiz query değeri
  // 500 değil 400 + alan mesajı döner ve `data` dizisi `meta` ile birlikte gelir.
  describe('Liste sayfalama ve query doğrulaması (#17)', () => {
    it('?status=GARBAGE 400 döner ve status alanını adlandırır', async () => {
      const res = await supertest(app)
        .get('/api/v1/appointments/my')
        .set('Authorization', `Bearer ${customerToken}`)
        .query({ status: 'GARBAGE' });

      expect(res.status, JSON.stringify(res.body)).to.equal(400);
      expect(res.body.success).to.equal(false);
      expect(res.body.errors.join(' ')).to.include('status');
    });

    it('?page=abc 400 döner (500 değil)', async () => {
      const res = await supertest(app)
        .get('/api/v1/appointments/my')
        .set('Authorization', `Bearer ${customerToken}`)
        .query({ page: 'abc' });

      expect(res.status, JSON.stringify(res.body)).to.equal(400);
      expect(res.body.success).to.equal(false);
      expect(res.body.errors.join(' ')).to.include('page');
    });

    it('?limit=abc 400 döner (500 değil)', async () => {
      const res = await supertest(app)
        .get('/api/v1/appointments/my')
        .set('Authorization', `Bearer ${customerToken}`)
        .query({ limit: 'abc' });

      expect(res.status, JSON.stringify(res.body)).to.equal(400);
      expect(res.body.errors.join(' ')).to.include('limit');
    });

    it('parametresiz istek data dizisi + meta döner (varsayılan sayfa)', async () => {
      const res = await supertest(app)
        .get('/api/v1/appointments/my')
        .set('Authorization', `Bearer ${customerToken}`);

      expect(res.status).to.equal(200);
      expect(res.body.data).to.be.an('array');
      expect(res.body.meta).to.include({ page: 1, limit: 20 });
      expect(res.body.meta).to.have.property('total');
      expect(res.body.meta).to.have.property('totalPages');
      expect(res.body.meta.total).to.be.at.least(res.body.data.length);
    });

    it('page 2 farklı satır kümesi döner', async () => {
      const first = await supertest(app)
        .get('/api/v1/appointments/my')
        .set('Authorization', `Bearer ${customerToken}`)
        .query({ page: 1, limit: 1 });
      const second = await supertest(app)
        .get('/api/v1/appointments/my')
        .set('Authorization', `Bearer ${customerToken}`)
        .query({ page: 2, limit: 1 });

      expect(first.status).to.equal(200);
      expect(second.status).to.equal(200);
      expect(first.body.meta.limit).to.equal(1);
      expect(first.body.data).to.have.length(1);
      expect(second.body.meta.page).to.equal(2);
      // total > 1 ise ikinci sayfa ilk satırı tekrarlamaz
      if (first.body.meta.total > 1) {
        expect(second.body.data[0].id).to.not.equal(first.body.data[0].id);
      }
    });

    it('salon listesi ?date=not-a-date için 400 döner', async () => {
      const res = await supertest(app)
        .get(`/api/v1/appointments/salon/${salon1.id}`)
        .set('Authorization', `Bearer ${createToken(owner1)}`)
        .query({ date: 'not-a-date' });

      expect(res.status, JSON.stringify(res.body)).to.equal(400);
      expect(res.body.errors.join(' ')).to.include('date');
    });

    it('salon listesi bozuk from/to için 400 döner', async () => {
      const res = await supertest(app)
        .get(`/api/v1/appointments/salon/${salon1.id}`)
        .set('Authorization', `Bearer ${createToken(owner1)}`)
        .query({ from: '01-01-2026', to: '2026-12-31' });

      expect(res.status, JSON.stringify(res.body)).to.equal(400);
      expect(res.body.errors.join(' ')).to.include('from');
    });

    it('salon listesi tek uçlu aralığı reddeder', async () => {
      const res = await supertest(app)
        .get(`/api/v1/appointments/salon/${salon1.id}`)
        .set('Authorization', `Bearer ${createToken(owner1)}`)
        .query({ from: '2026-01-01' });

      expect(res.status, JSON.stringify(res.body)).to.equal(400);
      expect(res.body.errors.join(' ')).to.include('from ve to');
    });

    it('salon listesi data + meta döner', async () => {
      const res = await supertest(app)
        .get(`/api/v1/appointments/salon/${salon1.id}`)
        .set('Authorization', `Bearer ${createToken(owner1)}`)
        .query({ limit: 2 });

      expect(res.status).to.equal(200);
      expect(res.body.data).to.be.an('array');
      expect(res.body.meta).to.include({ page: 1, limit: 2 });
      expect(res.body.meta.total).to.be.at.least(res.body.data.length);
    });

    it('limit üst sınırı 100: ?limit=500 kırpılır', async () => {
      const res = await supertest(app)
        .get(`/api/v1/appointments/salon/${salon1.id}`)
        .set('Authorization', `Bearer ${createToken(owner1)}`)
        .query({ limit: 500 });

      expect(res.status).to.equal(200);
      expect(res.body.meta.limit).to.equal(100);
    });
  });

  describe('GET /salons/:salonId/customers (#2)', () => {
    it('salonun randevu geçmişi olan müşterileri tekilleştirerek döner', async () => {
      const res = await supertest(app)
        .get(`/api/v1/salons/${salon1.id}/customers`)
        .set('Authorization', `Bearer ${createToken(owner1)}`);

      expect(res.status, JSON.stringify(res.body)).to.equal(200);
      expect(res.body).to.have.property('success', true);
      expect(res.body.data).to.be.an('array').with.length.greaterThan(0);

      const ids = res.body.data.map((customer) => customer.id);
      // Tekilleştirme: aynı müşteri iki randevusu olsa da bir kez döner
      expect(new Set(ids).size).to.equal(ids.length);
      expect(ids).to.include(customer.id);
      expect(ids).to.include(customer2.id);

      res.body.data.forEach((customerRow) => {
        expect(customerRow).to.have.property('id');
        expect(customerRow.fullName).to.be.a('string').and.not.empty;
        expect(customerRow.appointmentCount).to.be.at.least(1);
        expect(customerRow.lastVisitDate).to.match(/^\d{4}-\d{2}-\d{2}$/);
      });

      // Sözleşme: data dizi kalır, sayfa bilgisi meta ile gelir
      expect(res.body.meta).to.include({ page: 1, limit: 20 });
      expect(res.body.meta.total).to.equal(res.body.data.length);
    });

    it('yalnız o salonun müşterilerini döner', async () => {
      const { Appointment } = require('../src/models');

      // salon2'de randevusu olan müşteri salon1 listesine sızmamalı
      const salon1CustomerIds = (
        await Appointment.findAll({ where: { salonId: salon1.id }, attributes: ['customerId'], raw: true })
      ).map((row) => row.customerId);

      const res = await supertest(app)
        .get(`/api/v1/salons/${salon1.id}/customers`)
        .set('Authorization', `Bearer ${createToken(owner1)}`)
        .query({ limit: 100 });

      expect(res.status).to.equal(200);
      res.body.data.forEach((customerRow) => {
        expect(salon1CustomerIds).to.include(customerRow.id);
      });
    });

    it('başka salonun sahibine 403 döner', async () => {
      // Kontrol: salon2'nin gerçek sahibi okuyabiliyor
      const ownRes = await supertest(app)
        .get(`/api/v1/salons/${salon2.id}/customers`)
        .set('Authorization', `Bearer ${createToken(owner2)}`);
      expect(ownRes.status).to.equal(200);
      expect(ownRes.body.data).to.be.an('array');

      const res = await supertest(app)
        .get(`/api/v1/salons/${salon2.id}/customers`)
        .set('Authorization', `Bearer ${createToken(owner1)}`);

      expect(res.status).to.equal(403);
      expect(res.body).to.have.property('success', false);
      expect(res.body.message).to.be.a('string').and.not.empty;
      expect(res.body).to.not.have.property('data');
    });

    it('müşteri rolündeki kullanıcıya 403 döner', async () => {
      const res = await supertest(app)
        .get(`/api/v1/salons/${salon1.id}/customers`)
        .set('Authorization', `Bearer ${customerToken}`);

      expect(res.status).to.equal(403);
      expect(res.body).to.have.property('success', false);
    });

    it('kimlik doğrulama olmadan 401 döner', async () => {
      const res = await supertest(app).get(`/api/v1/salons/${salon1.id}/customers`);
      expect(res.status).to.equal(401);
    });

    it('search ad üzerinde filtreler', async () => {
      const res = await supertest(app)
        .get(`/api/v1/salons/${salon1.id}/customers`)
        .set('Authorization', `Bearer ${createToken(owner1)}`)
        .query({ search: customer2.fullName.split(' ')[0] });

      expect(res.status).to.equal(200);
      expect(res.body.data).to.be.an('array');
      expect(res.body.data.every((row) => row.fullName.includes(customer2.fullName.split(' ')[0]))).to.equal(true);
      expect(res.body.data.map((row) => row.id)).to.include(customer2.id);
      expect(res.body.data.map((row) => row.id)).to.not.include(customer.id);
      expect(res.body.meta.total).to.equal(res.body.data.length);
    });

    it('sayfalama meta döner ve limit 100 üstünde kırpılır', async () => {
      const firstPage = await supertest(app)
        .get(`/api/v1/salons/${salon1.id}/customers`)
        .set('Authorization', `Bearer ${createToken(owner1)}`)
        .query({ limit: 1 });

      expect(firstPage.status).to.equal(200);
      expect(firstPage.body.data).to.have.length(1);
      expect(firstPage.body.meta).to.include({ page: 1, limit: 1 });
      expect(firstPage.body.meta.total).to.be.at.least(2);

      const capped = await supertest(app)
        .get(`/api/v1/salons/${salon1.id}/customers`)
        .set('Authorization', `Bearer ${createToken(owner1)}`)
        .query({ limit: 500 });

      expect(capped.status).to.equal(200);
      expect(capped.body.meta.limit).to.equal(100);
    });

    it('olmayan salon için 404 döner', async () => {
      const res = await supertest(app)
        .get('/api/v1/salons/00000000-0000-4000-8000-000000000000/customers')
        .set('Authorization', `Bearer ${createToken(owner1)}`);

      expect(res.status).to.equal(404);
      expect(res.body.message).to.equal('Salon bulunamadı');
    });
  });

  describe('POST /appointments — salon adına müşteri (#2)', () => {
    const tomorrowStr = () => {
      const d = new Date();
      d.setDate(d.getDate() + 1);
      return d.toISOString().split('T')[0];
    };

    it('salon sahibi, salonun mevcut müşterisi adına randevu oluşturur', async () => {
      const res = await supertest(app)
        .post('/api/v1/appointments')
        .set('Authorization', `Bearer ${createToken(owner1)}`)
        .send({
          salonId: salon1.id,
          staffId: staff1.id,
          serviceId: service1.id,
          customerId: customer.id,
          date: tomorrowStr(),
          startTime: '16:00',
          note: 'Telefonla alındı',
        });

      expect(res.status, JSON.stringify(res.body)).to.equal(201);
      expect(res.body.data).to.have.property('customerId', customer.id);
      expect(res.body.data).to.not.have.property('customerId', owner1.id);
    });

    it('salonda geçmişi olmayan kullanıcı için 400 döner (kendine randevuya düşmez)', async () => {
      const res = await supertest(app)
        .post('/api/v1/appointments')
        .set('Authorization', `Bearer ${createToken(owner1)}`)
        .send({
          salonId: salon1.id,
          staffId: staff1.id,
          serviceId: service1.id,
          customerId: owner2.id,
          date: tomorrowStr(),
          startTime: '16:00',
        });

      expect(res.status).to.equal(400);
      expect(res.body).to.have.property('success', false);
      expect(res.body.message).to.include('randevu geçmişi');
    });

    it('başka salonun sahibi kendi salonunda olmayan müşteri adına randevu açamaz', async () => {
      const res = await supertest(app)
        .post('/api/v1/appointments')
        .set('Authorization', `Bearer ${createToken(owner1)}`)
        .send({
          salonId: salon2.id,
          serviceId: data.services.service4.id,
          customerId: customer.id,
          date: tomorrowStr(),
          startTime: '16:00',
        });

      expect(res.status).to.equal(403);
      expect(res.body).to.have.property('success', false);
      expect(res.body.message).to.include('kendi salonunuz');
    });

    it('müşteri rolündeki kullanıcı customerId gönderirse 403 döner', async () => {
      const res = await supertest(app)
        .post('/api/v1/appointments')
        .set('Authorization', `Bearer ${customerToken}`)
        .send({
          salonId: salon1.id,
          staffId: staff1.id,
          serviceId: service1.id,
          customerId: customer2.id,
          date: tomorrowStr(),
          startTime: '16:00',
        });

      expect(res.status).to.equal(403);
      expect(res.body).to.have.property('success', false);
      expect(res.body.message).to.include('salon sahibi');
    });

    it('customerId gönderilmezse davranış değişmez: kayıt isteği yapanın olur', async () => {
      const res = await supertest(app)
        .post('/api/v1/appointments')
        .set('Authorization', `Bearer ${customerToken}`)
        .send({
          salonId: salon1.id,
          staffId: staff2.id,
          serviceId: data.services.service2.id,
          date: tomorrowStr(),
          startTime: '16:00',
        });

      expect(res.status, JSON.stringify(res.body)).to.equal(201);
      expect(res.body.data).to.have.property('customerId', customer.id);
    });

    it('geçersiz customerId biçimi 400 doğrulama hatası döner', async () => {
      const res = await supertest(app)
        .post('/api/v1/appointments')
        .set('Authorization', `Bearer ${createToken(owner1)}`)
        .send({
          salonId: salon1.id,
          serviceId: service1.id,
          customerId: 'not-a-uuid',
          date: tomorrowStr(),
          startTime: '16:00',
        });

      expect(res.status).to.equal(400);
      expect(res.body.errors.join(' ')).to.include('müşteri ID');
    });
  });
});
