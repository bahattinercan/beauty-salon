const { DataTypes } = require('sequelize');
const { sequelize } = require('../config/database');

/**
 * Randevu ↔ hizmet bağlantı tablosu.
 *
 * Bir randevu birden fazla hizmet içerebilir. Fiyat ve süre satır bazında
 * saklanır: hizmet sonradan güncellense veya silinse bile randevunun o günkü
 * tutarı/süresi bozulmaz (`appointments.total_price` / `total_duration_minutes`
 * toplamları da aynı kaynaktan üretilir).
 *
 * `position` müşterinin seçim sırasını korur; API `services[]` dizisini bununla
 * sıralar.
 */
const AppointmentService = sequelize.define('AppointmentService', {
  id: {
    type: DataTypes.UUID,
    defaultValue: DataTypes.UUIDV4,
    primaryKey: true,
  },
  appointmentId: {
    type: DataTypes.UUID,
    allowNull: false,
    field: 'appointment_id',
  },
  serviceId: {
    type: DataTypes.UUID,
    allowNull: false,
    field: 'service_id',
  },
  price: {
    type: DataTypes.DECIMAL(10, 2),
    allowNull: false,
  },
  durationMinutes: {
    type: DataTypes.INTEGER,
    allowNull: false,
    field: 'duration_minutes',
  },
  position: {
    type: DataTypes.INTEGER,
    allowNull: false,
    defaultValue: 0,
  },
}, {
  tableName: 'appointment_services',
  timestamps: false,
  underscored: true,
  indexes: [
    { fields: ['appointment_id', 'service_id'], unique: true, name: 'appointment_services_unique' },
  ],
});

module.exports = AppointmentService;
