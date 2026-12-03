/**
 * #31 — `components/ui/Field.tsx` erişilebilirlik bağı.
 *
 * Sözleşme: `Field` hata/ipucu metnine kararlı bir `id` verir, kontrolü
 * `aria-describedby` + `aria-invalid` (+ `aria-required`) ile bağlar. Bağ TEK
 * yerde kurulur; `SalonEditDialog`, `ImageField` gibi çağıranlar elle
 * `aria-invalid` yazmaz.
 */
import { act, fireEvent, render, screen, waitFor } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { describe, expect, test, vi } from 'vitest';

import { Field, Input, Select, Textarea } from '@/components/ui/Field';
import ImageField from '@/components/salons/ImageField';
import SalonEditDialog, { type SalonEditSource } from '@/components/salons/SalonEditDialog';
import LocaleProvider from '@/providers/LocaleProvider';

/** Sözlük metinleri Türkçe çıksın diye gerçek `LocaleProvider` ile sarılır. */
const renderTr = (ui: React.ReactElement) =>
  render(<LocaleProvider initialMode="tr">{ui}</LocaleProvider>);

const describedText = (element: Element): string | undefined => {
  const ids = (element.getAttribute('aria-describedby') ?? '').split(/\s+/).filter(Boolean);
  const last = ids.at(-1);
  return last ? (document.getElementById(last)?.textContent ?? undefined) : undefined;
};

describe('Field — hata bağı (Input / Select / Textarea)', () => {
  test('Input: aria-describedby hata metnini taşıyan elemana çözülür', () => {
    render(
      <Field label="E-posta" htmlFor="a11y-mail" error="Geçersiz e-posta">
        <Input />
      </Field>
    );

    const input = screen.getByLabelText('E-posta');
    expect(input.getAttribute('aria-describedby')).toBe('a11y-mail-error');
    expect(input.getAttribute('aria-invalid')).toBe('true');
    expect(describedText(input)).toBe('Geçersiz e-posta');
    // Hata canlı bölge: göründüğünde ekran okuyucu duyurur.
    expect(screen.getByRole('alert').textContent).toBe('Geçersiz e-posta');
  });

  test('Select: hata bağı ve aria-invalid aynı şekilde kurulur', () => {
    render(
      <Field label="Dil" htmlFor="a11y-language" error="Geçersiz dil">
        <Select>
          <option value="tr">Türkçe</option>
        </Select>
      </Field>
    );

    const select = screen.getByLabelText('Dil');
    expect(select.tagName).toBe('SELECT');
    expect(select.getAttribute('aria-describedby')).toBe('a11y-language-error');
    expect(select.getAttribute('aria-invalid')).toBe('true');
    expect(describedText(select)).toBe('Geçersiz dil');
  });

  test('Textarea: hata bağı ve aria-invalid aynı şekilde kurulur', () => {
    render(
      <Field label="Not" htmlFor="a11y-note" error="En az 10 karakter">
        <Textarea />
      </Field>
    );

    const textarea = screen.getByLabelText('Not');
    expect(textarea.tagName).toBe('TEXTAREA');
    expect(textarea.getAttribute('aria-describedby')).toBe('a11y-note-error');
    expect(textarea.getAttribute('aria-invalid')).toBe('true');
    expect(describedText(textarea)).toBe('En az 10 karakter');
  });

  test('hata yokken ipucu bağlanır, aria-invalid yazılmaz', () => {
    render(
      <Field label="Telefon" htmlFor="a11y-tel" hint="+90 ile başlayın">
        <Input />
      </Field>
    );

    const input = screen.getByLabelText('Telefon');
    expect(input.getAttribute('aria-describedby')).toBe('a11y-tel-hint');
    expect(describedText(input)).toBe('+90 ile başlayın');
    expect(input.getAttribute('aria-invalid')).toBeNull();
    expect(screen.queryByRole('alert')).toBeNull();
  });

  test('required → aria-required; yıldız işareti görsel kalır', () => {
    render(
      <Field label="Şehir" htmlFor="a11y-city" required>
        <Input />
      </Field>
    );

    expect(screen.getByLabelText(/Şehir/).getAttribute('aria-required')).toBe('true');
    expect(screen.getByText('*')).toBeTruthy();
  });

  test('htmlFor verildiğinde çocuğa id miras kalır; kendi id`si ezilmez', () => {
    const { unmount } = render(
      <Field label="Adres" htmlFor="a11y-address">
        <Input />
      </Field>
    );
    expect(screen.getByLabelText('Adres').id).toBe('a11y-address');
    unmount();

    render(
      <Field label="Adres" htmlFor="a11y-address">
        <Input id="own-address" />
      </Field>
    );
    expect(screen.getByLabelText('Adres').id).toBe('own-address');
  });

  test('çocuğun kendi aria-describedby değeri korunur (birleştirilir)', () => {
    render(
      <Field label="Kod" htmlFor="a11y-code" error="Hatalı kod">
        <Input aria-describedby="existing-note" />
      </Field>
    );

    const input = screen.getByLabelText('Kod');
    expect(input.getAttribute('aria-describedby')).toBe('existing-note a11y-code-error');
  });
});

const pngFile = () => new File([new Uint8Array([137, 80, 78, 71])], 'logo.png', { type: 'image/png' });

describe('Field — bileşik alanlar bağı devralır', () => {
  test('ImageField: gizli dosya girdisi durum + hata metnini birlikte gösterir', async () => {
    vi.spyOn(globalThis, 'fetch').mockRejectedValue(new Error('yükleme başarısız'));
    renderTr(<ImageField label="Logo" value={null} onChange={() => {}} />);

    const input = screen.getByLabelText('Logo') as HTMLInputElement;
    expect(input.id).toBe('image-field-logo');
    expect(input.getAttribute('aria-describedby')).toContain('image-field-logo-durum');

    await act(async () => {
      fireEvent.change(input, { target: { files: [pngFile()] } });
    });
    await waitFor(() => expect(screen.getByRole('alert')).toBeTruthy());

    expect(input.getAttribute('aria-invalid')).toBe('true');
    expect(input.getAttribute('aria-describedby')).toContain('image-field-logo-error');
    expect(document.getElementById('image-field-logo-error')?.textContent).toBe('yükleme başarısız');
  });
});

const salon: SalonEditSource = {
  id: 'salon-1',
  name: 'Élégance Beauty',
  phone: '+902161234567',
  description: 'Saç ve cilt bakımı',
  address: 'Bağdat Cad. No:12',
  city: 'İstanbul',
  district: 'Kadıköy',
  latitude: 40.9905,
  longitude: 29.027,
  workingHours: { monday: { open: '09:00', close: '18:00' } },
  logoUrl: '/uploads/logo.png',
  coverImageUrl: null,
  galleryImages: [],
};

describe('Field — SalonEditDialog elle wiring yapmaz', () => {
  test('doğrulama hatası olan alan aria-invalid + aria-describedby alır', async () => {
    const user = userEvent.setup();
    renderTr(<SalonEditDialog open salon={salon} onClose={() => {}} onSaved={() => {}} />);

    const name = screen.getByLabelText(/Salon adı/) as HTMLInputElement;
    await user.clear(name);
    await user.click(screen.getByRole('button', { name: 'Kaydet' }));

    await waitFor(() => expect(name.getAttribute('aria-invalid')).toBe('true'));
    expect(name.getAttribute('aria-describedby')).toBe('salon-edit-name-error');
    const message = document.getElementById('salon-edit-name-error')?.textContent;
    expect(message).toBeTruthy();
    expect(screen.getAllByRole('alert').some((el) => el.textContent === message)).toBe(true);
  });
});
