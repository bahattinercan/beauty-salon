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

describe('Notification API', () => {
  let data;
  let owner1, owner2, customer, admin;
  let owner1Token, customerToken, adminToken;
  let Notification;

  before(async () => {
    await syncDB();
    data = await seedTestData();
    owner1 = data.users.owner1;
    owner2 = data.users.owner2;
    customer = data.users.customer;
    admin = data.users.admin;
    owner1Token = createToken(owner1);
    customerToken = createToken(customer);
    adminToken = createToken(admin);
    Notification = require('../src/models').Notification;
  });

  after(async () => {
    await teardownDB();
  });

  // ==================== GET /notifications ====================

  describe('GET /notifications', () => {
    it('should return 401 for unauthenticated request', async () => {
      const res = await supertest(app)
        .get('/api/v1/notifications');

      expect(res.status).to.equal(401);
      expect(res.body.success).to.equal(false);
    });

    it('should return user\'s notifications', async () => {
      const notif = await Notification.create({
        userId: customer.id,
        title: 'Test Bildirimi',
        body: 'Test içeriği',
        type: 'APPOINTMENT',
      });

      const res = await supertest(app)
        .get('/api/v1/notifications')
        .set('Authorization', `Bearer ${customerToken}`);

      expect(res.status).to.equal(200);
      expect(res.body.success).to.equal(true);
      expect(res.body.data).to.have.property('data');
      expect(res.body.data.data).to.be.an('array');
      expect(res.body.data.meta).to.have.property('total');
      expect(res.body.data.meta).to.have.property('totalPages');

      await notif.destroy();
    });

    it('should return notifications ordered by createdAt DESC', async () => {
      const oldNotif = await Notification.create({
        userId: customer.id,
        title: 'Eski Bildirim',
        body: 'Eski içerik',
        type: 'SYSTEM',
      });

      await new Promise(r => setTimeout(r, 10)); // ensure ordering

      const newNotif = await Notification.create({
        userId: customer.id,
        title: 'Yeni Bildirim',
        body: 'Yeni içerik',
        type: 'REVIEW',
      });

      const res = await supertest(app)
        .get('/api/v1/notifications')
        .set('Authorization', `Bearer ${customerToken}`);

      expect(res.status).to.equal(200);
      expect(res.body.data.data.length).to.be.greaterThanOrEqual(2);

      // Latest notification should be first
      const firstNotif = res.body.data.data.find(n => n.id === newNotif.id);
      const lastNotif = res.body.data.data.find(n => n.id === oldNotif.id);
      expect(res.body.data.data.indexOf(firstNotif)).to.be.lessThan(
        res.body.data.data.indexOf(lastNotif)
      );

      await oldNotif.destroy();
      await newNotif.destroy();
    });

    it('should filter by isRead=true', async () => {
      const readNotif = await Notification.create({
        userId: customer.id,
        title: 'Okunan',
        body: 'Okundu',
        type: 'SYSTEM',
        isRead: true,
      });

      const unreadNotif = await Notification.create({
        userId: customer.id,
        title: 'Okunmamış',
        body: 'Okunmamış içerik',
        type: 'SYSTEM',
        isRead: false,
      });

      const res = await supertest(app)
        .get('/api/v1/notifications')
        .query({ isRead: 'true' })
        .set('Authorization', `Bearer ${customerToken}`);

      expect(res.status).to.equal(200);
      const ids = res.body.data.data.map(n => n.id);
      expect(ids).to.include(readNotif.id);
      expect(ids).to.not.include(unreadNotif.id);

      await readNotif.destroy();
      await unreadNotif.destroy();
    });

    it('should filter by isRead=false', async () => {
      const unreadNotif = await Notification.create({
        userId: customer.id,
        title: 'Sadece Okunmamış',
        body: 'Test',
        type: 'ORDER',
        isRead: false,
      });

      const res = await supertest(app)
        .get('/api/v1/notifications')
        .query({ isRead: 'false' })
        .set('Authorization', `Bearer ${customerToken}`);

      expect(res.status).to.equal(200);
      const ids = res.body.data.data.map(n => n.id);
      expect(ids).to.include(unreadNotif.id);

      await unreadNotif.destroy();
    });

    it('should filter by type', async () => {
      const apptNotif = await Notification.create({
        userId: customer.id,
        title: 'Randevu Bildirimi',
        body: 'Randevu detayı',
        type: 'APPOINTMENT',
      });

      const reviewNotif = await Notification.create({
        userId: customer.id,
        title: 'Değerlendirme Bildirimi',
        body: 'Yorum detayı',
        type: 'REVIEW',
      });

      const res = await supertest(app)
        .get('/api/v1/notifications')
        .query({ type: 'APPOINTMENT' })
        .set('Authorization', `Bearer ${customerToken}`);

      expect(res.status).to.equal(200);
      const ids = res.body.data.data.map(n => n.id);
      expect(ids).to.include(apptNotif.id);
      expect(ids).to.not.include(reviewNotif.id);

      await apptNotif.destroy();
      await reviewNotif.destroy();
    });

    it('should support pagination', async () => {
      // Create multiple notifications
      for (let i = 0; i < 5; i++) {
        await Notification.create({
          userId: customer.id,
          title: `Bildirim ${i}`,
          body: `İçerik ${i}`,
          type: 'SYSTEM',
        });
      }

      const res1 = await supertest(app)
        .get('/api/v1/notifications')
        .query({ page: 1, limit: 2 })
        .set('Authorization', `Bearer ${customerToken}`);

      const res2 = await supertest(app)
        .get('/api/v1/notifications')
        .query({ page: 2, limit: 2 })
        .set('Authorization', `Bearer ${customerToken}`);

      expect(res1.status).to.equal(200);
      expect(res2.status).to.equal(200);
      expect(res1.body.data.data.length).to.be.lessThanOrEqual(2);
      expect(res2.body.data.data.length).to.be.lessThanOrEqual(2);

      // Meta information
      expect(res1.body.data.meta).to.have.property('page', 1);
      expect(res1.body.data.meta).to.have.property('limit', 2);
      expect(res1.body.data.meta).to.have.property('totalPages');
      expect(res1.body.data.meta).to.have.property('total');

      // Cleanup
      const all = await Notification.findAll({ where: { userId: customer.id, title: { [require('sequelize').Op.like]: '%Bildirim%' } } });
      for (const n of all) await n.destroy();
    });

    it('should only return the authenticated user\'s notifications', async () => {
      const ownerNotif = await Notification.create({
        userId: owner1.id,
        title: 'Owner Bildirimi',
        body: 'Owner içeriği',
        type: 'SYSTEM',
      });

      const res = await supertest(app)
        .get('/api/v1/notifications')
        .set('Authorization', `Bearer ${customerToken}`);

      expect(res.status).to.equal(200);
      const ids = res.body.data.data.map(n => n.id);
      expect(ids).to.not.include(ownerNotif.id);

      await ownerNotif.destroy();
    });
  });

  // ==================== GET /notifications/unread-count ====================

  describe('GET /notifications/unread-count', () => {
    it('should return 401 for unauthenticated request', async () => {
      const res = await supertest(app)
        .get('/api/v1/notifications/unread-count');

      expect(res.status).to.equal(401);
    });

    it('should return correct unread count', async () => {
      const unread1 = await Notification.create({
        userId: customer.id,
        title: 'Okunmamış 1',
        body: 'Test',
        type: 'SYSTEM',
        isRead: false,
      });

      const unread2 = await Notification.create({
        userId: customer.id,
        title: 'Okunmamış 2',
        body: 'Test',
        type: 'REVIEW',
        isRead: false,
      });

      const readNotif = await Notification.create({
        userId: customer.id,
        title: 'Okunan',
        body: 'Test',
        type: 'SYSTEM',
        isRead: true,
      });

      const res = await supertest(app)
        .get('/api/v1/notifications/unread-count')
        .set('Authorization', `Bearer ${customerToken}`);

      expect(res.status).to.equal(200);
      expect(res.body.success).to.equal(true);
      expect(res.body.data).to.have.property('count');
      expect(res.body.data.count).to.equal(2);

      await unread1.destroy();
      await unread2.destroy();
      await readNotif.destroy();
    });

    it('should return count 0 when no unread notifications', async () => {
      await Notification.create({
        userId: customer.id,
        title: 'Okunan',
        body: 'Test',
        type: 'SYSTEM',
        isRead: true,
      });

      const res = await supertest(app)
        .get('/api/v1/notifications/unread-count')
        .set('Authorization', `Bearer ${customerToken}`);

      expect(res.status).to.equal(200);
      expect(res.body.data.count).to.equal(0);

      await Notification.destroy({ where: { userId: customer.id, title: 'Okunan' } });
    });
  });

  // ==================== PATCH /notifications/:id/read ====================

  describe('PATCH /notifications/:id/read', () => {
    it('should return 401 for unauthenticated request', async () => {
      const res = await supertest(app)
        .patch('/api/v1/notifications/some-id/read');

      expect(res.status).to.equal(401);
    });

    it('should mark notification as read', async () => {
      const notif = await Notification.create({
        userId: customer.id,
        title: 'İşaretlenecek Bildirim',
        body: 'Test',
        type: 'APPOINTMENT',
        isRead: false,
      });

      const res = await supertest(app)
        .patch(`/api/v1/notifications/${notif.id}/read`)
        .set('Authorization', `Bearer ${customerToken}`);

      expect(res.status).to.equal(200);
      expect(res.body.success).to.equal(true);
      expect(res.body.data.isRead).to.equal(true);

      await notif.destroy();
    });

    it('should return 404 for non-existent notification', async () => {
      const res = await supertest(app)
        .patch('/api/v1/notifications/00000000-0000-0000-0000-000000000000/read')
        .set('Authorization', `Bearer ${customerToken}`);

      expect(res.status).to.equal(404);
    });

    it('should return 404 when trying to mark another user\'s notification', async () => {
      const ownerNotif = await Notification.create({
        userId: owner1.id,
        title: 'Owner Bildirimi',
        body: 'Test',
        type: 'SYSTEM',
        isRead: false,
      });

      const res = await supertest(app)
        .patch(`/api/v1/notifications/${ownerNotif.id}/read`)
        .set('Authorization', `Bearer ${customerToken}`);

      expect(res.status).to.equal(404);

      await ownerNotif.destroy();
    });
  });

  // ==================== PATCH /notifications/read-all ====================

  describe('PATCH /notifications/read-all', () => {
    it('should return 401 for unauthenticated request', async () => {
      const res = await supertest(app)
        .patch('/api/v1/notifications/read-all');

      expect(res.status).to.equal(401);
    });

    it('should mark all unread notifications as read', async () => {
      const notif1 = await Notification.create({
        userId: customer.id,
        title: 'Top 1',
        body: 'Test',
        type: 'SYSTEM',
        isRead: false,
      });

      const notif2 = await Notification.create({
        userId: customer.id,
        title: 'Top 2',
        body: 'Test',
        type: 'REVIEW',
        isRead: false,
      });

      const alreadyRead = await Notification.create({
        userId: customer.id,
        title: 'Zaten Okunan',
        body: 'Test',
        type: 'SYSTEM',
        isRead: true,
      });

      const res = await supertest(app)
        .patch('/api/v1/notifications/read-all')
        .set('Authorization', `Bearer ${customerToken}`);

      expect(res.status).to.equal(200);
      expect(res.body.success).to.equal(true);
      expect(res.body.data.message).to.include('okundu');

      // Verify all are now read
      const unreadCount = await Notification.count({
        where: { userId: customer.id, isRead: false },
      });
      expect(unreadCount).to.equal(0);

      await notif1.destroy();
      await notif2.destroy();
      await alreadyRead.destroy();
    });

    it('should only affect the authenticated user\'s notifications', async () => {
      const ownerUnread = await Notification.create({
        userId: owner1.id,
        title: 'Owner Okunmamış',
        body: 'Test',
        type: 'SYSTEM',
        isRead: false,
      });

      const res = await supertest(app)
        .patch('/api/v1/notifications/read-all')
        .set('Authorization', `Bearer ${customerToken}`);

      expect(res.status).to.equal(200);

      // Owner's notification should still be unread
      const ownerNotif = await Notification.findByPk(ownerUnread.id);
      expect(ownerNotif.isRead).to.equal(false);

      await ownerUnread.destroy();
    });
  });

  // ==================== DELETE /notifications/:id ====================

  describe('DELETE /notifications/:id', () => {
    it('should return 401 for unauthenticated request', async () => {
      const res = await supertest(app)
        .delete('/api/v1/notifications/some-id');

      expect(res.status).to.equal(401);
    });

    it('should delete the notification', async () => {
      const notif = await Notification.create({
        userId: customer.id,
        title: 'Silinecek Bildirim',
        body: 'Test',
        type: 'SYSTEM',
      });

      const res = await supertest(app)
        .delete(`/api/v1/notifications/${notif.id}`)
        .set('Authorization', `Bearer ${customerToken}`);

      expect(res.status).to.equal(200);
      expect(res.body.success).to.equal(true);
      expect(res.body.data.message).to.include('silindi');

      // Verify deletion
      const deleted = await Notification.findByPk(notif.id);
      expect(deleted).to.be.null;
    });

    it('should return 404 for non-existent notification', async () => {
      const res = await supertest(app)
        .delete('/api/v1/notifications/00000000-0000-0000-0000-000000000000')
        .set('Authorization', `Bearer ${customerToken}`);

      expect(res.status).to.equal(404);
    });

    it('should return 404 when trying to delete another user\'s notification', async () => {
      const ownerNotif = await Notification.create({
        userId: owner1.id,
        title: 'Owner Bildirimi',
        body: 'Test',
        type: 'SYSTEM',
      });

      const res = await supertest(app)
        .delete(`/api/v1/notifications/${ownerNotif.id}`)
        .set('Authorization', `Bearer ${customerToken}`);

      expect(res.status).to.equal(404);

      // Verify owner's notification still exists
      const stillExists = await Notification.findByPk(ownerNotif.id);
      expect(stillExists).to.not.be.null;

      await ownerNotif.destroy();
    });
  });

  // ==================== Olay bildirimleri (#4) ====================

  describe('Event notifications (#4)', () => {
    const { notifySalonOwner, NOTIFICATION_EVENTS } = require('../src/utils/notificationEvents');

    // Randevu +7 gün: seed randevularıyla çakışmayan gelecek tarih.
    const futureDate = () => {
      const date = new Date();
      date.setDate(date.getDate() + 7);
      return date.toISOString().split('T')[0];
    };

    const appointments = (startTime) =>
      supertest(app)
        .post('/api/v1/appointments')
        .set('Authorization', `Bearer ${customerToken}`)
        .send({
          salonId: data.salons.salon1.id,
          staffId: data.staff.staff1.id,
          serviceIds: [data.services.service1.id],
          date: futureDate(),
          startTime,
        });

    const notificationsFor = async (userId, event) => {
      const rows = await Notification.findAll({ where: { userId } });
      return rows.filter((row) => row.data && row.data.event === event);
    };

    it('yeni randevu salon sahibine TEK bildirim yazar', async () => {
      const res = await appointments('10:00');
      expect(res.status).to.equal(201);
      const appointmentId = res.body.data.id;

      const created = (await notificationsFor(owner1.id, NOTIFICATION_EVENTS.APPOINTMENT_CREATED))
        .filter((row) => row.data.eventId === appointmentId);

      expect(created).to.have.length(1);
      expect(created[0].type).to.equal('APPOINTMENT');
      expect(created[0].isRead).to.equal(false);
      expect(created[0].data.customerName).to.equal(customer.fullName);
      expect(created[0].data.appointmentId).to.equal(appointmentId);

      // Alıcı yalnız salon sahibi: müşteri ve diğer salon sahibi bildirim almaz.
      const forCustomer = (await notificationsFor(customer.id, NOTIFICATION_EVENTS.APPOINTMENT_CREATED))
        .filter((row) => row.data.eventId === appointmentId);
      expect(forCustomer).to.have.length(0);

      const forOtherOwner = (await notificationsFor(owner2.id, NOTIFICATION_EVENTS.APPOINTMENT_CREATED))
        .filter((row) => row.data.eventId === appointmentId);
      expect(forOtherOwner).to.have.length(0);
    });

    it('bildirim merkezi bu kaydı okunmamış olarak listeler', async () => {
      const res = await appointments('11:00');
      const appointmentId = res.body.data.id;

      const list = await supertest(app)
        .get('/api/v1/notifications')
        .set('Authorization', `Bearer ${owner1Token}`)
        .query({ type: 'APPOINTMENT' });

      expect(list.status).to.equal(200);
      const item = list.body.data.data.find((n) => n.data && n.data.eventId === appointmentId);
      expect(item).to.not.equal(undefined);
      expect(item.isRead).to.equal(false);
    });

    it('ayni olay ayni aliciya ikinci kez yazılmaz', async () => {
      const payload = {
        salon: data.salons.salon1,
        event: NOTIFICATION_EVENTS.APPOINTMENT_CREATED,
        eventId: 'event-dup-1',
        title: 'Yeni randevu',
        body: 'Yinelenen olay testi',
      };

      const first = await notifySalonOwner(payload);
      const second = await notifySalonOwner(payload);

      expect(first).to.not.equal(null);
      expect(second).to.equal(null);

      const rows = (await notificationsFor(owner1.id, NOTIFICATION_EVENTS.APPOINTMENT_CREATED))
        .filter((row) => row.data.eventId === 'event-dup-1');
      expect(rows).to.have.length(1);
    });

    it('müşteri iptali salon sahibine bildirim yazar, ikinci iptal yazmaz', async () => {
      const created = await appointments('12:00');
      const appointmentId = created.body.data.id;

      const cancelPath = `/api/v1/appointments/${appointmentId}/cancel`;
      const first = await supertest(app)
        .patch(cancelPath)
        .set('Authorization', `Bearer ${customerToken}`)
        .send({ reason: 'Planım değişti' });
      expect(first.status).to.equal(200);

      const afterFirst = (await notificationsFor(owner1.id, NOTIFICATION_EVENTS.APPOINTMENT_CANCELLED))
        .filter((row) => row.data.eventId === appointmentId);
      expect(afterFirst).to.have.length(1);
      expect(afterFirst[0].data.reason).to.equal('Planım değişti');

      // Aynı olay ikinci kez iptal edilemez: yeni bildirim de oluşmaz.
      const second = await supertest(app)
        .patch(cancelPath)
        .set('Authorization', `Bearer ${customerToken}`);
      expect(second.status).to.equal(400);

      const afterSecond = (await notificationsFor(owner1.id, NOTIFICATION_EVENTS.APPOINTMENT_CANCELLED))
        .filter((row) => row.data.eventId === appointmentId);
      expect(afterSecond).to.have.length(1);
    });

    it('salon sahibinin kendi iptali bildirim üretmez, admin iptali üretir', async () => {
      const byOwner = await appointments('13:00');
      const ownerCancel = await supertest(app)
        .patch(`/api/v1/appointments/${byOwner.body.data.id}/status`)
        .set('Authorization', `Bearer ${owner1Token}`)
        .send({ status: 'CANCELLED' });
      expect(ownerCancel.status).to.equal(200);

      const ownerRows = (await notificationsFor(owner1.id, NOTIFICATION_EVENTS.APPOINTMENT_CANCELLED))
        .filter((row) => row.data.eventId === byOwner.body.data.id);
      expect(ownerRows).to.have.length(0);

      const byAdmin = await appointments('14:00');
      const adminCancel = await supertest(app)
        .patch(`/api/v1/appointments/${byAdmin.body.data.id}/status`)
        .set('Authorization', `Bearer ${adminToken}`)
        .send({ status: 'CANCELLED' });
      expect(adminCancel.status).to.equal(200);

      const adminRows = (await notificationsFor(owner1.id, NOTIFICATION_EVENTS.APPOINTMENT_CANCELLED))
        .filter((row) => row.data.eventId === byAdmin.body.data.id);
      expect(adminRows).to.have.length(1);
    });

    it('yeni yorum salon sahibine TEK bildirim yazar', async () => {
      const { Appointment } = require('../src/models');
      const past = new Date();
      past.setDate(past.getDate() - 3);
      const appointment = await Appointment.create({
        customerId: customer.id,
        salonId: data.salons.salon1.id,
        staffId: data.staff.staff1.id,
        serviceId: data.services.service1.id,
        date: past.toISOString().split('T')[0],
        startTime: '09:00:00',
        endTime: '09:45:00',
        status: 'COMPLETED',
      });

      const res = await supertest(app)
        .post('/api/v1/reviews')
        .set('Authorization', `Bearer ${customerToken}`)
        .send({ appointmentId: appointment.id, rating: 5, comment: 'Harika bir deneyim' });
      expect(res.status).to.equal(201);

      const rows = (await notificationsFor(owner1.id, NOTIFICATION_EVENTS.REVIEW_CREATED))
        .filter((row) => row.data.eventId === res.body.data.id);

      expect(rows).to.have.length(1);
      expect(rows[0].type).to.equal('REVIEW');
      expect(rows[0].data.rating).to.equal(5);
      expect(rows[0].data.customerName).to.equal(customer.fullName);
    });
  });

  // ==================== Müşteri olay bildirimleri (#17) ====================

  describe('Customer event notifications (#17)', () => {
    const { notifyUser, NOTIFICATION_EVENTS } = require('../src/utils/notificationEvents');
    const { Appointment, Review } = require('../src/models');

    const dateOffset = (days) => {
      const date = new Date();
      date.setDate(date.getDate() + days);
      return date.toISOString().split('T')[0];
    };

    const createCustomerAppointment = (startTime) =>
      supertest(app)
        .post('/api/v1/appointments')
        .set('Authorization', `Bearer ${customerToken}`)
        .send({
          salonId: data.salons.salon1.id,
          staffId: data.staff.staff1.id,
          serviceIds: [data.services.service1.id],
          date: dateOffset(8),
          startTime,
        });

    const notificationsFor = async (userId, event, eventId) => {
      const rows = await Notification.findAll({ where: { userId } });
      return rows.filter(
        (row) => row.data && row.data.event === event && row.data.eventId === eventId
      );
    };

    it('appointment.confirmed: salon sahibi onayladığında müşteriye TEK bildirim yazar, tekrarda çoğaltmaz', async () => {
      const created = await createCustomerAppointment('09:00');
      expect(created.status).to.equal(201);
      const appointmentId = created.body.data.id;

      const res = await supertest(app)
        .patch(`/api/v1/appointments/${appointmentId}/status`)
        .set('Authorization', `Bearer ${owner1Token}`)
        .send({ status: 'CONFIRMED' });
      expect(res.status).to.equal(200);

      const rows = await notificationsFor(
        customer.id,
        NOTIFICATION_EVENTS.APPOINTMENT_CONFIRMED,
        appointmentId
      );
      expect(rows).to.have.length(1);
      expect(rows[0].userId).to.equal(customer.id);
      expect(rows[0].type).to.equal('APPOINTMENT');
      expect(rows[0].data.event).to.equal('appointment.confirmed');
      expect(rows[0].data.salonId).to.equal(data.salons.salon1.id);

      // Repeated transition fails (400) and duplicate notifyUser call is a no-op.
      const repeat = await supertest(app)
        .patch(`/api/v1/appointments/${appointmentId}/status`)
        .set('Authorization', `Bearer ${owner1Token}`)
        .send({ status: 'CONFIRMED' });
      expect(repeat.status).to.equal(400);

      const dup = await notifyUser({
        userId: customer.id,
        actorId: owner1.id,
        event: NOTIFICATION_EVENTS.APPOINTMENT_CONFIRMED,
        eventId: appointmentId,
        title: 'Randevu onaylandı',
        body: 'Tekrar testi',
      });
      expect(dup).to.equal(null);

      const after = await notificationsFor(
        customer.id,
        NOTIFICATION_EVENTS.APPOINTMENT_CONFIRMED,
        appointmentId
      );
      expect(after).to.have.length(1);
    });

    it('appointment.cancelled: salon sahibi veya admin iptalinde müşteriye TEK bildirim yazar, müşteri kendi iptalinde almaz', async () => {
      const byOwnerAppt = await createCustomerAppointment('10:00');
      expect(byOwnerAppt.status).to.equal(201);
      const ownerApptId = byOwnerAppt.body.data.id;

      const ownerCancel = await supertest(app)
        .patch(`/api/v1/appointments/${ownerApptId}/status`)
        .set('Authorization', `Bearer ${owner1Token}`)
        .send({ status: 'CANCELLED' });
      expect(ownerCancel.status).to.equal(200);

      const custRowsOwnerCancel = await notificationsFor(
        customer.id,
        NOTIFICATION_EVENTS.APPOINTMENT_CANCELLED,
        ownerApptId
      );
      expect(custRowsOwnerCancel).to.have.length(1);
      expect(custRowsOwnerCancel[0].userId).to.equal(customer.id);
      expect(custRowsOwnerCancel[0].type).to.equal('APPOINTMENT');
      expect(custRowsOwnerCancel[0].data.event).to.equal('appointment.cancelled');

      // Repeated transition does not create a second row.
      const repeatOwnerCancel = await supertest(app)
        .patch(`/api/v1/appointments/${ownerApptId}/status`)
        .set('Authorization', `Bearer ${owner1Token}`)
        .send({ status: 'CANCELLED' });
      expect(repeatOwnerCancel.status).to.equal(400);
      expect(
        await notificationsFor(customer.id, NOTIFICATION_EVENTS.APPOINTMENT_CANCELLED, ownerApptId)
      ).to.have.length(1);

      // Admin cancel also notifies customer (and salon owner).
      const byAdminAppt = await createCustomerAppointment('11:00');
      expect(byAdminAppt.status).to.equal(201);
      const adminApptId = byAdminAppt.body.data.id;

      const adminCancel = await supertest(app)
        .patch(`/api/v1/appointments/${adminApptId}/status`)
        .set('Authorization', `Bearer ${adminToken}`)
        .send({ status: 'CANCELLED' });
      expect(adminCancel.status).to.equal(200);

      const custRowsAdminCancel = await notificationsFor(
        customer.id,
        NOTIFICATION_EVENTS.APPOINTMENT_CANCELLED,
        adminApptId
      );
      expect(custRowsAdminCancel).to.have.length(1);
      expect(custRowsAdminCancel[0].type).to.equal('APPOINTMENT');
      expect(custRowsAdminCancel[0].data.event).to.equal('appointment.cancelled');

      // Customer cancelling its own appointment must NOT notify itself.
      const byCustomerAppt = await createCustomerAppointment('12:00');
      expect(byCustomerAppt.status).to.equal(201);
      const customerApptId = byCustomerAppt.body.data.id;

      const selfCancel = await supertest(app)
        .patch(`/api/v1/appointments/${customerApptId}/cancel`)
        .set('Authorization', `Bearer ${customerToken}`)
        .send({ reason: 'Kendi iptalim' });
      expect(selfCancel.status).to.equal(200);

      const selfRows = await notificationsFor(
        customer.id,
        NOTIFICATION_EVENTS.APPOINTMENT_CANCELLED,
        customerApptId
      );
      expect(selfRows).to.have.length(0);
    });

    it('appointment.completed: randevu tamamlandığında müşteriye TEK bildirim yazar, tekrarda çoğaltmaz', async () => {
      const appointment = await Appointment.create({
        customerId: customer.id,
        salonId: data.salons.salon1.id,
        staffId: data.staff.staff1.id,
        serviceId: data.services.service1.id,
        date: dateOffset(-2),
        startTime: '10:00:00',
        endTime: '10:45:00',
        status: 'CONFIRMED',
      });

      const res = await supertest(app)
        .patch(`/api/v1/appointments/${appointment.id}/status`)
        .set('Authorization', `Bearer ${owner1Token}`)
        .send({ status: 'COMPLETED' });
      expect(res.status).to.equal(200);

      const rows = await notificationsFor(
        customer.id,
        NOTIFICATION_EVENTS.APPOINTMENT_COMPLETED,
        appointment.id
      );
      expect(rows).to.have.length(1);
      expect(rows[0].userId).to.equal(customer.id);
      expect(rows[0].type).to.equal('APPOINTMENT');
      expect(rows[0].data.event).to.equal('appointment.completed');

      const repeat = await supertest(app)
        .patch(`/api/v1/appointments/${appointment.id}/status`)
        .set('Authorization', `Bearer ${owner1Token}`)
        .send({ status: 'COMPLETED' });
      expect(repeat.status).to.equal(400);
      expect(
        await notificationsFor(customer.id, NOTIFICATION_EVENTS.APPOINTMENT_COMPLETED, appointment.id)
      ).to.have.length(1);
    });

    it('appointment.no_show: randevu NO_SHOW işaretlendiğinde müşteriye TEK bildirim yazar, tekrarda çoğaltmaz', async () => {
      const appointment = await Appointment.create({
        customerId: customer.id,
        salonId: data.salons.salon1.id,
        staffId: data.staff.staff1.id,
        serviceId: data.services.service1.id,
        date: dateOffset(-1),
        startTime: '14:00:00',
        endTime: '14:45:00',
        status: 'CONFIRMED',
      });

      const res = await supertest(app)
        .patch(`/api/v1/appointments/${appointment.id}/status`)
        .set('Authorization', `Bearer ${owner1Token}`)
        .send({ status: 'NO_SHOW' });
      expect(res.status).to.equal(200);

      const rows = await notificationsFor(
        customer.id,
        NOTIFICATION_EVENTS.APPOINTMENT_NO_SHOW,
        appointment.id
      );
      expect(rows).to.have.length(1);
      expect(rows[0].userId).to.equal(customer.id);
      expect(rows[0].type).to.equal('APPOINTMENT');
      expect(rows[0].data.event).to.equal('appointment.no_show');

      const repeat = await supertest(app)
        .patch(`/api/v1/appointments/${appointment.id}/status`)
        .set('Authorization', `Bearer ${owner1Token}`)
        .send({ status: 'NO_SHOW' });
      expect(repeat.status).to.equal(400);
      expect(
        await notificationsFor(customer.id, NOTIFICATION_EVENTS.APPOINTMENT_NO_SHOW, appointment.id)
      ).to.have.length(1);
    });

    it('review.replied: salon sahibi yoruma yanıt verdiğinde müşteriye TEK bildirim yazar, ikinci yanıtta çoğaltmaz', async () => {
      const appointment = await Appointment.create({
        customerId: customer.id,
        salonId: data.salons.salon1.id,
        staffId: data.staff.staff1.id,
        serviceId: data.services.service1.id,
        date: dateOffset(-4),
        startTime: '11:00:00',
        endTime: '11:45:00',
        status: 'COMPLETED',
      });

      const review = await Review.create({
        customerId: customer.id,
        salonId: data.salons.salon1.id,
        appointmentId: appointment.id,
        rating: 5,
        comment: 'Yanıt bildirimi testi',
      });

      const firstReply = await supertest(app)
        .patch(`/api/v1/reviews/${review.id}/reply`)
        .set('Authorization', `Bearer ${owner1Token}`)
        .send({ reply: 'Çok teşekkür ederiz!' });
      expect(firstReply.status).to.equal(200);

      const rows = await notificationsFor(
        customer.id,
        NOTIFICATION_EVENTS.REVIEW_REPLIED,
        review.id
      );
      expect(rows).to.have.length(1);
      expect(rows[0].userId).to.equal(customer.id);
      expect(rows[0].type).to.equal('REVIEW');
      expect(rows[0].data.event).to.equal('review.replied');
      expect(rows[0].data.salonId).to.equal(data.salons.salon1.id);

      // Updating the reply does not create a second notification row.
      const secondReply = await supertest(app)
        .patch(`/api/v1/reviews/${review.id}/reply`)
        .set('Authorization', `Bearer ${owner1Token}`)
        .send({ reply: 'Güncellenmiş yanıtımız!' });
      expect(secondReply.status).to.equal(200);

      const after = await notificationsFor(
        customer.id,
        NOTIFICATION_EVENTS.REVIEW_REPLIED,
        review.id
      );
      expect(after).to.have.length(1);
    });

    it('notifyUser: aktör alıcı ile aynıysa bildirim yazmaz', async () => {
      const result = await notifyUser({
        userId: customer.id,
        actorId: customer.id,
        event: NOTIFICATION_EVENTS.APPOINTMENT_CONFIRMED,
        eventId: 'self-actor-check-1',
        title: 'Kendi işlemi',
        body: 'Yazılmamalı',
      });
      expect(result).to.equal(null);

      const rows = await notificationsFor(
        customer.id,
        NOTIFICATION_EVENTS.APPOINTMENT_CONFIRMED,
        'self-actor-check-1'
      );
      expect(rows).to.have.length(0);
    });
  });
});
