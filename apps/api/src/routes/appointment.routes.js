const router = require('express').Router();
const appointmentController = require('../controllers/appointment.controller');
const { authenticate, authorize } = require('../middlewares/auth');
const { createAppointmentValidator, availableSlotsValidator, myAppointmentsQueryValidator, salonAppointmentsQueryValidator } = require('../validators/appointment.validator');
const { applyUuidParams } = require('../validators/uuid.validator');
const validate = require('../middlewares/validate');

// Geçersiz UUID -> 404 (Postgres uuid kolonunda 500'e düşmesin)
applyUuidParams(router, { salonId: 'Salon bulunamadı', id: 'Randevu bulunamadı' });

router.post('/', authenticate, createAppointmentValidator, validate, appointmentController.create);
router.get('/my', authenticate, myAppointmentsQueryValidator, validate, appointmentController.getMyAppointments);
router.get('/available-slots', availableSlotsValidator, validate, appointmentController.getAvailableSlots);
router.get('/salon/:salonId', authenticate, authorize('SALON_OWNER', 'ADMIN'), salonAppointmentsQueryValidator, validate, appointmentController.getSalonAppointments);
router.patch('/:id/status', authenticate, authorize('SALON_OWNER', 'ADMIN'), appointmentController.updateStatus);
router.patch('/:id/cancel', authenticate, appointmentController.cancel);

module.exports = router;
