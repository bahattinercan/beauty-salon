const app = require('../src/app');
const { syncDB, seedTestData, teardownDB } = require('./setup');
const jwt = require('jsonwebtoken');
const chai = require('chai');
const supertest = require('supertest');

const { expect } = chai;

const JWT_SECRET = process.env.JWT_SECRET || 'test-jwt-secret-key-for-unit-tests-only-32chars!';

const createToken = (user) => jwt.sign(
  { sub: user.id, email: user.email, role: user.role },
  JWT_SECRET,
  { expiresIn: '15m' }
);

// #15 — pasif çalışan yönetim ekranından erişilebilir kalmalı.
describe('Staff list includeInactive (#15)', () => {
  let data;
  let owner1, owner2, salon1;
  let ownerToken, otherOwnerToken;
  let Staff;

  before(async () => {
    await syncDB();
    data = await seedTestData();
    owner1 = data.users.owner1;
    owner2 = data.users.owner2;
    salon1 = data.salons.salon1;
    ownerToken = createToken(owner1);
    otherOwnerToken = createToken(owner2);
    Staff = require('../src/models').Staff;
  });

  after(async () => {
    await teardownDB();
  });

  const createInactiveStaff = () => Staff.create({
    salonId: salon1.id,
    fullName: 'Pasif Personel',
    title: 'Test Uzmanı',
    isActive: false,
  });

  it('bayraksız liste pasif çalışanı gizler (varsayılan sözleşme)', async () => {
    const inactive = await createInactiveStaff();

    const res = await supertest(app).get(`/api/v1/salons/${salon1.id}/staff`);

    expect(res.status).to.equal(200);
    expect(res.body.success).to.equal(true);
    expect(res.body.data.map((s) => s.id)).to.not.include(inactive.id);
    expect(res.body.data.every((s) => s.isActive === true)).to.equal(true);
  });

  it('includeInactive=false varsayılan yanıtla birebir aynıdır', async () => {
    const inactive = await createInactiveStaff();

    const plain = await supertest(app).get(`/api/v1/salons/${salon1.id}/staff`);
    const explicitOff = await supertest(app)
      .get(`/api/v1/salons/${salon1.id}/staff?includeInactive=false`);

    expect(explicitOff.status).to.equal(plain.status);
    expect(Object.keys(explicitOff.body).sort()).to.deep.equal(Object.keys(plain.body).sort());
    expect(explicitOff.body.data).to.deep.equal(plain.body.data);
    expect(explicitOff.body.data.map((s) => s.id)).to.not.include(inactive.id);
  });

  it('sahip includeInactive=true ile pasif çalışanı görür', async () => {
    const inactive = await createInactiveStaff();

    const res = await supertest(app)
      .get(`/api/v1/salons/${salon1.id}/staff?includeInactive=true`)
      .set('Authorization', `Bearer ${ownerToken}`);

    expect(res.status).to.equal(200);
    expect(res.body.success).to.equal(true);
    expect(res.body.data).to.be.an('array');

    const found = res.body.data.find((s) => s.id === inactive.id);
    expect(found).to.be.an('object');
    expect(found.isActive).to.equal(false);
    expect(found.fullName).to.equal('Pasif Personel');

    // Bayrak yalnız filtreyi açar: satır biçimi (anahtarlar) aktif satırla aynı kalır.
    const active = res.body.data.find((s) => s.isActive === true);
    expect(Object.keys(found).sort()).to.deep.equal(Object.keys(active).sort());
  });

  it('pasife alınan çalışan bayrakla erişilebilir, aktifleştirilince varsayılan listeye döner', async () => {
    const staff = await Staff.create({
      salonId: salon1.id,
      fullName: 'Geri Acilacak Personel',
      title: 'Kuaför',
      isActive: true,
    });

    const deactivate = await supertest(app)
      .patch(`/api/v1/staff/${staff.id}`)
      .set('Authorization', `Bearer ${ownerToken}`)
      .send({ isActive: false });
    expect(deactivate.status).to.equal(200);

    const withInactive = await supertest(app)
      .get(`/api/v1/salons/${salon1.id}/staff?includeInactive=true`)
      .set('Authorization', `Bearer ${ownerToken}`);
    expect(withInactive.body.data.map((s) => s.id)).to.include(staff.id);

    const reactivate = await supertest(app)
      .patch(`/api/v1/staff/${staff.id}`)
      .set('Authorization', `Bearer ${ownerToken}`)
      .send({ isActive: true });
    expect(reactivate.status).to.equal(200);

    const defaultList = await supertest(app).get(`/api/v1/salons/${salon1.id}/staff`);
    expect(defaultList.body.data.map((s) => s.id)).to.include(staff.id);
  });

  it('başka salonun sahibine 403 döner', async () => {
    await createInactiveStaff();

    const res = await supertest(app)
      .get(`/api/v1/salons/${salon1.id}/staff?includeInactive=true`)
      .set('Authorization', `Bearer ${otherOwnerToken}`);

    expect(res.status).to.equal(403);
    expect(res.body.success).to.equal(false);
  });

  it('token olmadan 401 döner', async () => {
    const res = await supertest(app)
      .get(`/api/v1/salons/${salon1.id}/staff?includeInactive=true`);

    expect(res.status).to.equal(401);
    expect(res.body.success).to.equal(false);
  });

  it('olmayan salon için 403 döner', async () => {
    const res = await supertest(app)
      .get('/api/v1/salons/00000000-0000-0000-0000-000000000000/staff?includeInactive=true')
      .set('Authorization', `Bearer ${ownerToken}`);

    expect(res.status).to.equal(403);
  });
});
