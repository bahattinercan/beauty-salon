'use strict';

const { randomUUID } = require('crypto');

/**
 * Çoklu hizmet randevusu (AP: multi-service booking).
 *
 * 1. `appointment_services` bağlantı tablosunu kurar (appointment_id, service_id,
 *    price, duration_minutes, position).
 * 2. `appointments` tablosuna toplamları ekler: `total_price`,
 *    `total_duration_minutes`.
 * 3. Mevcut tek hizmetli randevuları geriye dönük doldurur: her randevu için bir
 *    bağlantı satırı + toplamlar. `appointments.service_id` ana hizmet olarak
 *    korunur, böylece eski istemciler okumaya devam eder.
 *
 * Idempotent: tablo/kolon varlığı `describeTable` ile, satırlar `NOT EXISTS` ile
 * kontrol edilir; kısmen uygulanmış şemada tekrar koşmak hata vermez.
 */

const TABLE = 'appointment_services';

module.exports = {
  async up(queryInterface, Sequelize) {
    const tables = await queryInterface.showAllTables();
    if (!tables.includes(TABLE)) {
      await queryInterface.createTable(TABLE, {
        id: {
          type: Sequelize.UUID,
          defaultValue: Sequelize.UUIDV4,
          primaryKey: true,
          allowNull: false,
        },
        appointment_id: {
          type: Sequelize.UUID,
          allowNull: false,
          references: { model: 'appointments', key: 'id' },
          onUpdate: 'CASCADE',
          onDelete: 'CASCADE',
        },
        service_id: {
          type: Sequelize.UUID,
          allowNull: false,
          references: { model: 'services', key: 'id' },
          onUpdate: 'CASCADE',
          onDelete: 'RESTRICT',
        },
        price: {
          type: Sequelize.DECIMAL(10, 2),
          allowNull: false,
        },
        duration_minutes: {
          type: Sequelize.INTEGER,
          allowNull: false,
        },
        position: {
          type: Sequelize.INTEGER,
          allowNull: false,
          defaultValue: 0,
        },
      });

      await queryInterface.addIndex(TABLE, ['appointment_id', 'service_id'], {
        unique: true,
        name: 'appointment_services_unique',
      });
      await queryInterface.addIndex(TABLE, ['appointment_id'], {
        name: 'appointment_services_appointment_idx',
      });
    }

    const appointmentColumns = await queryInterface.describeTable('appointments');
    if (!appointmentColumns.total_price) {
      await queryInterface.addColumn('appointments', 'total_price', {
        type: Sequelize.DECIMAL(10, 2),
        allowNull: true,
      });
    }
    if (!appointmentColumns.total_duration_minutes) {
      await queryInterface.addColumn('appointments', 'total_duration_minutes', {
        type: Sequelize.INTEGER,
        allowNull: true,
      });
    }

    // Geriye dönük doldurma: bağlantı satırı olmayan randevular için ana hizmet.
    const [rows] = await queryInterface.sequelize.query(`
      SELECT a.id AS appointment_id, a.service_id, s.price, s.duration_minutes
      FROM appointments a
      JOIN services s ON s.id = a.service_id
      WHERE NOT EXISTS (
        SELECT 1 FROM ${TABLE} x WHERE x.appointment_id = a.id
      )
    `);

    if (rows.length > 0) {
      await queryInterface.bulkInsert(
        TABLE,
        rows.map((row) => ({
          id: randomUUID(),
          appointment_id: row.appointment_id,
          service_id: row.service_id,
          price: row.price,
          duration_minutes: row.duration_minutes,
          position: 0,
        }))
      );
    }

    await queryInterface.sequelize.query(`
      UPDATE appointments a
      SET total_price = t.total_price,
          total_duration_minutes = t.total_duration_minutes
      FROM (
        SELECT appointment_id,
               SUM(price) AS total_price,
               SUM(duration_minutes) AS total_duration_minutes
        FROM ${TABLE}
        GROUP BY appointment_id
      ) t
      WHERE a.id = t.appointment_id
    `);
  },

  async down(queryInterface) {
    const appointmentColumns = await queryInterface.describeTable('appointments');
    if (appointmentColumns.total_duration_minutes) {
      await queryInterface.removeColumn('appointments', 'total_duration_minutes');
    }
    if (appointmentColumns.total_price) {
      await queryInterface.removeColumn('appointments', 'total_price');
    }

    const tables = await queryInterface.showAllTables();
    if (tables.includes(TABLE)) {
      await queryInterface.dropTable(TABLE);
    }
  },
};
