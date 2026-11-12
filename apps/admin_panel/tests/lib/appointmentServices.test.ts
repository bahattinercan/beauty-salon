/**
 * `src/lib/appointmentServices.ts`
 *
 * Randevu yanıtı çoklu hizmet (`services[]` + `totalPrice`) döndürür; eski
 * kayıtlarda yalnız `service` vardır. Panelin tek satırda gösterdiği ad ve
 * toplam tutar iki biçimde de aynı olmalı. Modül saf: `node:test` ile koşar.
 */
import { test } from 'node:test';
import assert from 'node:assert/strict';

import { serviceNamesOf, totalPriceOf } from '../../src/lib/appointmentServices.ts';

test('çoklu hizmette adlar seçim sırasına göre birleştirilir', () => {
  const appointment = {
    services: [
      { id: 's1', name: 'Saç Kesimi', price: 250, durationMinutes: 45 },
      { id: 's2', name: 'Cilt Bakımı', price: 400, durationMinutes: 60 },
    ],
    totalPrice: 650,
    service: { name: 'Saç Kesimi', price: 250 },
  };

  assert.equal(serviceNamesOf(appointment), 'Saç Kesimi + Cilt Bakımı');
  assert.equal(totalPriceOf(appointment), 650);
});

test('tek hizmetli eski kayıtta service alanına düşer', () => {
  const appointment = { service: { name: 'Manikür', price: 150 } };

  assert.equal(serviceNamesOf(appointment), 'Manikür');
  assert.equal(totalPriceOf(appointment), 150);
});

test('totalPrice yoksa satır fiyatları toplanır', () => {
  const appointment = {
    services: [
      { id: 's1', name: 'A', price: 100.5 },
      { id: 's2', name: 'B', price: 200 },
    ],
  };

  assert.equal(totalPriceOf(appointment), 300.5);
});

test('hizmet yoksa tire ve sıfır döner', () => {
  const appointment = {};

  assert.equal(serviceNamesOf(appointment), '—');
  assert.equal(totalPriceOf(appointment), 0);
});
