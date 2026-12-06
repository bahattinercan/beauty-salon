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

const dateAfter = (days) => {
  const now = new Date();
  const d = new Date(Date.UTC(now.getFullYear(), now.getMonth(), now.getDate()));
  // Anchor on the next Monday, then advance by `days` weekdays so tests never hit a weekend.
  const daysUntilMonday = ((8 - d.getUTCDay()) % 7) || 7;
  d.setUTCDate(d.getUTCDate() + daysUntilMonday);
  let remaining = days;
  while (remaining > 0) {
    d.setUTCDate(d.getUTCDate() + 1);
    const dow = d.getUTCDay();
    if (dow !== 0 && dow !== 6) {
      remaining -= 1;
    }
  }
  return d.toISOString().split('T')[0];
};

describe('Appointment API — multiple services', () => {
  let data;
  let customer, salon1, salon2, staff1, staff2, service1, service2, service3, service4;
  let customerToken, adminToken;

  before(async () => {
    await syncDB();
    data = await seedTestData();
    customer = data.users.customer;
    salon1 = data.salons.salon1;
    salon2 = data.salons.salon2;
    staff1 = data.staff.staff1;
    staff2 = data.staff.staff2;
    service1 = data.services.service1; // Saç Kesimi — 45 dk, 250 (staff1)
    service2 = data.services.service2; // Manikür — 45 dk, 150 (staff2)
    service3 = data.services.service3; // Cilt Bakımı — 60 dk, 400 (staff1 + staff2)
    service4 = data.services.service4; // salon2 hizmeti
    customerToken = createToken(customer);
    adminToken = createToken(data.users.admin);
  });

  after(async () => {
    await teardownDB();
  });

  const book = (payload) => supertest(app)
    .post('/api/v1/appointments')
    .set('Authorization', `Bearer ${customerToken}`)
    .send(payload);

  it('creates one appointment for two services with summed duration and price', async () => {
    const res = await book({
      salonId: salon1.id,
      serviceIds: [service1.id, service3.id],
      date: dateAfter(5),
      startTime: '10:00',
    });

    expect(res.status).to.equal(201);
    expect(res.body.data.services).to.have.length(2);
    expect(res.body.data.services.map((s) => s.name)).to.deep.equal(['Saç Kesimi', 'Cilt Bakımı']);
    expect(res.body.data.totalPrice).to.equal(650);
    expect(res.body.data.totalDurationMinutes).to.equal(105);
    // 10:00 + 105 dk = 11:45
    expect(res.body.data.endTime).to.equal('11:45');
    // Ana hizmet ilk seçilen hizmet, geriye dönük alanlar korunur
    expect(res.body.data.serviceId).to.equal(service1.id);
    expect(res.body.data.service.name).to.equal('Saç Kesimi');
    // Otomatik atama: iki hizmeti de sunan tek çalışan staff1
    expect(res.body.data.staffId).to.equal(staff1.id);
  });

  it('keeps legacy single-service payload working', async () => {
    const res = await book({
      salonId: salon1.id,
      serviceId: service1.id,
      date: dateAfter(6),
      startTime: '09:00',
    });

    expect(res.status).to.equal(201);
    expect(res.body.data.services).to.have.length(1);
    expect(res.body.data.services[0].id).to.equal(service1.id);
    expect(res.body.data.totalPrice).to.equal(250);
    expect(res.body.data.totalDurationMinutes).to.equal(45);
    expect(res.body.data.endTime).to.equal('09:45');
  });

  it('rejects a request without any service', async () => {
    const res = await book({
      salonId: salon1.id,
      date: dateAfter(6),
      startTime: '10:00',
    });

    expect(res.status).to.equal(400);
    expect(res.body.success).to.equal(false);
  });

  it('rejects the same service selected twice', async () => {
    const res = await book({
      salonId: salon1.id,
      serviceIds: [service1.id, service1.id],
      date: dateAfter(6),
      startTime: '10:00',
    });

    expect(res.status).to.equal(400);
    expect(res.body.errors.join(' ')).to.include('birden fazla');
  });

  it('rejects more than five services', async () => {
    const res = await book({
      salonId: salon1.id,
      serviceIds: [
        service1.id, service2.id, service3.id, service1.id, service2.id, service3.id,
      ],
      date: dateAfter(6),
      startTime: '10:00',
    });

    expect(res.status).to.equal(400);
  });

  it('rejects a service from another salon', async () => {
    const res = await book({
      salonId: salon1.id,
      serviceIds: [service1.id, service4.id],
      date: dateAfter(6),
      startTime: '10:00',
    });

    expect(res.status).to.equal(400);
    expect(res.body.message).to.include('salona ait değil');
  });

  it('rejects a staff member who does not perform every selected service', async () => {
    const res = await book({
      salonId: salon1.id,
      staffId: staff2.id, // service1'i sunmuyor
      serviceIds: [service1.id, service2.id],
      date: dateAfter(6),
      startTime: '10:00',
    });

    expect(res.status).to.equal(400);
    expect(res.body.message).to.include('tamamını sunmuyor');
  });

  it('returns 409 when no capable staff is free for the whole block', async () => {
    const date = dateAfter(7);
    // staff1 tek yetkin çalışan: 10:00 bloğunu iki hizmetle doldur
    const first = await book({
      salonId: salon1.id,
      staffId: staff1.id,
      serviceIds: [service1.id, service3.id],
      date,
      startTime: '10:00',
    });
    expect(first.status).to.equal(201);

    const second = await book({
      salonId: salon1.id,
      serviceIds: [service1.id, service3.id],
      date,
      startTime: '11:00', // 10:00-11:45 bloğuyla çakışır
    });

    expect(second.status).to.equal(409);
  });

  it('returns available slots sized by the combined duration', async () => {
    const date = dateAfter(8);

    const single = await supertest(app)
      .get('/api/v1/appointments/available-slots')
      .set('Authorization', `Bearer ${customerToken}`)
      .query({ salonId: salon1.id, staffId: staff1.id, serviceId: service1.id, date });

    const combined = await supertest(app)
      .get('/api/v1/appointments/available-slots')
      .set('Authorization', `Bearer ${customerToken}`)
      .query({
        salonId: salon1.id,
        staffId: staff1.id,
        serviceIds: `${service1.id},${service3.id}`,
        date,
      });

    expect(single.status).to.equal(200);
    expect(combined.status).to.equal(200);
    expect(combined.body.data.length).to.be.greaterThan(0);
    // 105 dk blok, 45 dk bloktan daha az başlangıç saati bırakır
    expect(combined.body.data.length).to.be.lessThan(single.body.data.length);
  });

  it('returns services[] and totals in GET /appointments/my', async () => {
    const res = await supertest(app)
      .get('/api/v1/appointments/my')
      .set('Authorization', `Bearer ${customerToken}`);

    expect(res.status).to.equal(200);
    const multi = res.body.data.find((appointment) => appointment.services.length === 2);
    expect(multi).to.exist;
    expect(multi.totalPrice).to.equal(650);
    expect(multi.totalDurationMinutes).to.equal(105);
    expect(multi.service.name).to.equal(multi.services[0].name);
  });

  it('returns services[] and totals in the admin appointment list', async () => {
    const res = await supertest(app)
      .get('/api/v1/admin/appointments?limit=50')
      .set('Authorization', `Bearer ${adminToken}`);

    expect(res.status).to.equal(200);
    const multi = res.body.data.data.find((appointment) => appointment.services.length === 2);
    expect(multi).to.exist;
    expect(multi.services[1].name).to.equal('Cilt Bakımı');
    expect(multi.totalPrice).to.equal(650);
  });

  it('counts the full multi-service total in admin revenue', async () => {
    const { Appointment, AppointmentService, Service, Staff, ServiceCategory } = require('../src/models');
    const staff = await Staff.create({
      salonId: salon2.id,
      fullName: 'Revenue Staff',
      title: 'Uzman',
      isActive: true,
    });
    const category = await ServiceCategory.findOne();
    const pedicure = await Service.create({
      salonId: salon2.id,
      categoryId: category.id,
      name: 'Ek Hizmet',
      price: 500,
      durationMinutes: 60,
      isActive: true,
    });

    const appointment = await Appointment.create({
      customerId: customer.id,
      salonId: salon2.id,
      staffId: staff.id,
      serviceId: service4.id,
      totalPrice: 700,
      totalDurationMinutes: 120,
      date: dateAfter(9),
      startTime: '10:00:00',
      endTime: '12:00:00',
      status: 'COMPLETED',
    });
    await AppointmentService.bulkCreate([
      {
        appointmentId: appointment.id,
        serviceId: service4.id,
        price: 200,
        durationMinutes: 60,
        position: 0,
      },
      {
        appointmentId: appointment.id,
        serviceId: pedicure.id,
        price: 500,
        durationMinutes: 60,
        position: 1,
      },
    ]);

    const res = await supertest(app)
      .get('/api/v1/admin/dashboard')
      .set('Authorization', `Bearer ${adminToken}`);

    expect(res.status).to.equal(200);
    // salon1'deki tamamlanmış randevu (250) + 700 = 950
    expect(res.body.data.stats.totalRevenue).to.equal(950);
  });
});
