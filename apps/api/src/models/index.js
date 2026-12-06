const { Model } = require('sequelize');
const User = require('./User');
const Salon = require('./Salon');
const Staff = require('./Staff');
const ServiceCategory = require('./ServiceCategory');
const Service = require('./Service');
const StaffService = require('./StaffService');
const Appointment = require('./Appointment');
const AppointmentService = require('./AppointmentService');
const Review = require('./Review');
const Favorite = require('./Favorite');
const Product = require('./Product');
const Notification = require('./Notification');
const Setting = require('./Setting');

// ==================== İLİŞKİLER ====================

// User <-> Salon (Salon Owner)
User.hasMany(Salon, { foreignKey: 'owner_id', as: 'ownedSalons' });
Salon.belongsTo(User, { foreignKey: 'owner_id', as: 'owner' });

// Salon <-> Staff
Salon.hasMany(Staff, { foreignKey: 'salon_id', as: 'staff' });
Staff.belongsTo(Salon, { foreignKey: 'salon_id', as: 'salon' });

// ServiceCategory <-> Service
ServiceCategory.hasMany(Service, { foreignKey: 'category_id', as: 'services' });
Service.belongsTo(ServiceCategory, { foreignKey: 'category_id', as: 'category' });

// Salon <-> Service
Salon.hasMany(Service, { foreignKey: 'salon_id', as: 'services' });
Service.belongsTo(Salon, { foreignKey: 'salon_id', as: 'salon' });

// Staff <-> Service (Many-to-Many)
Staff.belongsToMany(Service, { through: StaffService, foreignKey: 'staff_id', otherKey: 'service_id', as: 'services' });
Service.belongsToMany(Staff, { through: StaffService, foreignKey: 'service_id', otherKey: 'staff_id', as: 'staffMembers' });

// Appointment ilişkileri
User.hasMany(Appointment, { foreignKey: 'customer_id', as: 'appointments' });
Appointment.belongsTo(User, { foreignKey: 'customer_id', as: 'customer' });

Salon.hasMany(Appointment, { foreignKey: 'salon_id', as: 'appointments' });
Appointment.belongsTo(Salon, { foreignKey: 'salon_id', as: 'salon' });

Staff.hasMany(Appointment, { foreignKey: 'staff_id', as: 'appointments' });
Appointment.belongsTo(Staff, { foreignKey: 'staff_id', as: 'staff' });

Service.hasMany(Appointment, { foreignKey: 'service_id', as: 'appointments' });
Appointment.belongsTo(Service, { foreignKey: 'service_id', as: 'service' });

// Appointment <-> Service (Many-to-Many, satır başına fiyat/süre snapshot'ı)
Appointment.hasMany(AppointmentService, { foreignKey: 'appointment_id', as: 'items' });
AppointmentService.belongsTo(Appointment, { foreignKey: 'appointment_id', as: 'appointment' });
AppointmentService.belongsTo(Service, { foreignKey: 'service_id', as: 'service' });
Service.hasMany(AppointmentService, { foreignKey: 'service_id', as: 'appointmentItems' });

// Review ilişkileri
User.hasMany(Review, { foreignKey: 'customer_id', as: 'reviews' });
Review.belongsTo(User, { foreignKey: 'customer_id', as: 'customer' });

Salon.hasMany(Review, { foreignKey: 'salon_id', as: 'reviews' });
Review.belongsTo(Salon, { foreignKey: 'salon_id', as: 'salon' });

Appointment.hasOne(Review, { foreignKey: 'appointment_id', as: 'review' });
Review.belongsTo(Appointment, { foreignKey: 'appointment_id', as: 'appointment' });

// Favorite ilişkileri
User.belongsToMany(Salon, { through: Favorite, foreignKey: 'user_id', otherKey: 'salon_id', as: 'favoriteSalons' });
Salon.belongsToMany(User, { through: Favorite, foreignKey: 'salon_id', otherKey: 'user_id', as: 'favoritedBy' });
// Through model üzerinden doğrudan erişim (include için gerekli)
Favorite.belongsTo(User, { foreignKey: 'user_id', as: 'user' });
Favorite.belongsTo(Salon, { foreignKey: 'salon_id', as: 'salon' });

// Product
Salon.hasMany(Product, { foreignKey: 'salon_id', as: 'products' });
Product.belongsTo(Salon, { foreignKey: 'salon_id', as: 'salon' });

// Notification
User.hasMany(Notification, { foreignKey: 'user_id', as: 'notifications' });
Notification.belongsTo(User, { foreignKey: 'user_id', as: 'user' });

// ==================== SERIALIZATION (#16) ====================
// Global underscored: true causes Sequelize to emit both camelCase (salonId)
// and snake_case (salon_id) keys on association FKs. Strip snake_case keys
// when their camelCase counterpart exists on the same object.
const toCamelCase = (str) => str.replace(/_([a-z])/g, (_, ch) => ch.toUpperCase());

const stripSnakeCaseDuplicates = (value) => {
  if (Array.isArray(value)) {
    return value.map(stripSnakeCaseDuplicates);
  }
  if (value && typeof value === 'object' && !(value instanceof Date)) {
    const cleaned = {};
    for (const [key, val] of Object.entries(value)) {
      if (key.includes('_')) {
        const camelKey = toCamelCase(key);
        if (Object.prototype.hasOwnProperty.call(value, camelKey)) {
          continue;
        }
      }
      cleaned[key] = stripSnakeCaseDuplicates(val);
    }
    return cleaned;
  }
  return value;
};

const models = {
  User,
  Salon,
  Staff,
  ServiceCategory,
  Service,
  StaffService,
  Appointment,
  AppointmentService,
  Review,
  Favorite,
  Product,
  Notification,
  Setting,
};

Object.values(models).forEach((model) => {
  const baseToJSON = model.prototype.toJSON || Model.prototype.toJSON;
  model.prototype.toJSON = function toJSON() {
    return stripSnakeCaseDuplicates(baseToJSON.call(this));
  };
});

module.exports = models;
