/**
 * Randevu yanıtındaki çoklu hizmet bilgisini panelde gösterilecek biçime çevirir.
 *
 * API bir randevuda birden fazla hizmet döndürebilir: `services[]` (seçim sırasına
 * göre) + `totalPrice`. Eski kayıtlarda yalnız `service` alanı vardır; iki biçim de
 * aynı metne/sayıya indirgenir.
 */
export interface AppointmentServiceItem {
  id: string;
  name: string;
  price?: number;
  durationMinutes?: number;
}

interface ServiceSource {
  services?: AppointmentServiceItem[];
  service?: { name: string; price?: number };
  totalPrice?: number;
}

/** "Manikür + Cilt Bakımı" — tek hizmette yalnız ad. */
export function serviceNamesOf(appointment: ServiceSource): string {
  const names = (appointment.services ?? [])
    .map((item) => item.name)
    .filter((name) => Boolean(name));
  if (names.length > 0) return names.join(' + ');
  return appointment.service?.name ?? '—';
}

/** Tüm hizmetlerin toplamı; `totalPrice` yoksa satırlardan/eski alandan hesaplanır. */
export function totalPriceOf(appointment: ServiceSource): number {
  if (typeof appointment.totalPrice === 'number') return appointment.totalPrice;

  const items = appointment.services ?? [];
  if (items.length > 0) {
    return items.reduce((sum, item) => sum + (item.price ?? 0), 0);
  }
  return appointment.service?.price ?? 0;
}
