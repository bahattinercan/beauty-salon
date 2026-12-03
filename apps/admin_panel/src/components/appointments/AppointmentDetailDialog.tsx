'use client';

import { useMemo } from 'react';
import { totalPriceOf } from "@/lib/appointmentServices";
import Dialog from '@/components/ui/Dialog';
import Button from '@/components/ui/Button';
import { StatusBadge, APPOINTMENT_STATUS, localizeStatusMap } from '@/components/ui/Badge';
import { EMPTY_VALUE, formatMoney, formatShortDate } from '@/lib/format';
import { useI18n } from '@/providers/LocaleProvider';

/**
 * Randevu detay modalı **salt okunurdur**: ağ çağrısı, form ve kaydet yoktur.
 * Veri zaten tablo satırından gelir (`GET /admin/appointments` satırı), bu yüzden
 * diyalog kendi fetch'ini yapmaz.
 *
 * Etiketler `appointments.detail.*`, durum rozeti `ui.badge.appointment.*`
 * anahtarlarından çevrilir; renk tonu paylaşılan `APPOINTMENT_STATUS` haritasında kalır.
 * Harita `localizeStatusMap` ile üretilir: değer başına elle girdi yok, bilinmeyen
 * değer `resolveStatusLabel` üzerinden görünür fallback'e düşer.
 */
export interface AppointmentDetail {
  id: string;
  date: string;
  startTime: string;
  endTime: string;
  status: string;
  customer?: { fullName: string; email: string };
  salon?: { name: string };
  staff?: { fullName: string };
  service?: { name: string; price: number };
  services?: { id: string; name: string; price?: number; durationMinutes?: number }[];
  totalPrice?: number;
  note?: string | null;
  cancellationReason?: string | null;
  createdAt?: string;
}

function Row({ label, children }: { label: string; children: React.ReactNode }) {
  return (
    <>
      <dt className="text-fg-muted">{label}</dt>
      <dd className="font-medium text-fg">{children}</dd>
    </>
  );
}

export default function AppointmentDetailDialog({
  open,
  appointment,
  onClose,
}: {
  open: boolean;
  appointment: AppointmentDetail | null;
  onClose: () => void;
}) {
  const { locale, t } = useI18n();
  // Rozet etiketi aktif dile çevrilir, ton paylaşılan haritadan gelir (Badge değişmez).
  const statusMap = useMemo(() => localizeStatusMap(APPOINTMENT_STATUS, t), [t]);

  return (
    <Dialog
      open={open}
      onClose={onClose}
      title={t('appointments.detail.title')}
      size="md"
      footer={
        <Button variant="ghost" onClick={onClose}>
          {t('appointments.detail.close')}
        </Button>
      }
    >
      {appointment ? (
        <dl className="grid grid-cols-1 gap-x-6 gap-y-3 sm:grid-cols-[10rem_1fr]">
          <Row label={t('appointments.detail.customer')}>
            {appointment.customer ? (
              <>
                <span>{appointment.customer.fullName}</span>
                <span className="block text-sm font-normal text-fg-muted">
                  {appointment.customer.email}
                </span>
              </>
            ) : (
              EMPTY_VALUE
            )}
          </Row>
          <Row label={t('appointments.detail.salon')}>{appointment.salon?.name ?? EMPTY_VALUE}</Row>
          <Row label={t('appointments.detail.service')}>
            {appointment.services?.length ? (
              <ul className="space-y-1">
                {appointment.services.map((item) => (
                  <li key={item.id}>
                    {item.name}
                    {typeof item.price === 'number' ? (
                      <span className="ml-2 text-fg-muted">{formatMoney(item.price, locale)}</span>
                    ) : null}
                  </li>
                ))}
              </ul>
            ) : (
              appointment.service?.name ?? EMPTY_VALUE
            )}
          </Row>
          <Row label={t('appointments.detail.staff')}>{appointment.staff?.fullName ?? EMPTY_VALUE}</Row>
          <Row label={t('appointments.detail.when')}>
            {`${formatShortDate(appointment.date, locale)} ${appointment.startTime.slice(0, 5)}–${appointment.endTime.slice(0, 5)}`}
          </Row>
          <Row label={t('appointments.detail.price')}>
            {appointment.services?.length || typeof appointment.service?.price === 'number'
              ? formatMoney(totalPriceOf(appointment), locale)
              : EMPTY_VALUE}
          </Row>
          <Row label={t('appointments.detail.status')}>
            <StatusBadge map={statusMap} value={appointment.status} />
          </Row>
          <Row label={t('appointments.detail.note')}>{appointment.note ?? EMPTY_VALUE}</Row>
          {appointment.status === 'CANCELLED' ? (
            <Row label={t('appointments.detail.cancellationReason')}>{appointment.cancellationReason ?? EMPTY_VALUE}</Row>
          ) : null}
          <Row label={t('appointments.detail.createdAt')}>
            {appointment.createdAt ? formatShortDate(appointment.createdAt, locale) : EMPTY_VALUE}
          </Row>
        </dl>
      ) : null}
    </Dialog>
  );
}
