/**
 * AP-003 — `components/ThemeToggle.tsx`
 *
 * Kapsam: `role=radiogroup` sözleşmesi, başlangıç temasının localStorage'dan
 * okunması ve seçimin `app_theme` anahtarına yazılması. `src/` değişmez:
 * bileşen gerçek `ThemeProvider` ile sarılır, yalnız jsdom'un sağlamadığı
 * `matchMedia` `tests/unit/setup.ts` içinde stub'lanır.
 *
 * #29 — etiketler artık `shell.theme.*` anahtarlarından gelir; bu yüzden test
 * bileşeni gerçek `LocaleProvider` ile sarar ve iki dilde erişilebilir adı ölçer.
 */
import { describe, expect, test } from 'vitest';
import { render, screen } from '@testing-library/react';
import userEvent from '@testing-library/user-event';

import ThemeToggle from '@/components/ThemeToggle';
import LocaleProvider from '@/providers/LocaleProvider';
import ThemeProvider, { THEME_STORAGE_KEY } from '@/providers/ThemeProvider';
import { LOCALE_STORAGE_KEY, type LocaleMode } from '@/lib/i18n';

function renderToggle(mode: LocaleMode = 'tr') {
  localStorage.removeItem(LOCALE_STORAGE_KEY);
  return render(
    <LocaleProvider initialMode={mode}>
      <ThemeProvider>
        <ThemeToggle />
      </ThemeProvider>
    </LocaleProvider>
  );
}

describe('ThemeToggle', () => {
  test('"Tema" adlı radiogroup içinde üç seçenek sunar (Açık/Koyu/Sistem)', () => {
    renderToggle();
    expect(screen.getByRole('radiogroup', { name: 'Tema' })).toBeTruthy();
    const radios = screen.getAllByRole('radio');
    expect(radios).toHaveLength(3);
    expect(radios.map((r) => r.getAttribute('aria-label'))).toEqual([
      'Açık',
      'Koyu',
      'Sistem',
    ]);
  });

  // #29 — İngilizce modda etiketler Türkçe kalmamalı.
  test('İngilizce modda radiogroup "Theme", seçenekler "Light/Dark/System" adını verir', () => {
    renderToggle('en');

    expect(screen.getByRole('radiogroup', { name: 'Theme' })).toBeTruthy();
    expect(
      screen.getAllByRole('radio').map((r) => r.getAttribute('aria-label'))
    ).toEqual(['Light', 'Dark', 'System']);
    expect(screen.queryByRole('radiogroup', { name: 'Tema' })).toBeNull();
    expect(screen.getByRole('radio', { name: 'Dark' }).getAttribute('title')).toBe('Dark');
  });

  test('dil değişince etiketler yeni dile geçer (aynı bileşen, iki render)', () => {
    const { unmount } = renderToggle('tr');
    expect(screen.getByRole('radio', { name: 'Açık' })).toBeTruthy();
    unmount();

    renderToggle('en');
    expect(screen.getByRole('radio', { name: 'Light' })).toBeTruthy();
    expect(screen.queryByRole('radio', { name: 'Açık' })).toBeNull();
  });

  test('kayıt yokken varsayılan tema "Sistem" seçili gelir', () => {
    renderToggle();
    expect(screen.getByRole('radio', { name: 'Sistem' }).getAttribute('aria-checked')).toBe(
      'true'
    );
    expect(screen.getByRole('radio', { name: 'Açık' }).getAttribute('aria-checked')).toBe(
      'false'
    );
  });

  test('kayıtlı tema "light" ise açılışta "Açık" seçili olur', () => {
    localStorage.setItem(THEME_STORAGE_KEY, 'light');
    renderToggle();
    expect(screen.getByRole('radio', { name: 'Açık' }).getAttribute('aria-checked')).toBe(
      'true'
    );
    expect(document.documentElement.style.colorScheme).toBe('light');
  });

  test('"Koyu"ya tıklamak seçimi değiştirir ve app_theme anahtarına yazar', async () => {
    const user = userEvent.setup();
    renderToggle();

    await user.click(screen.getByRole('radio', { name: 'Koyu' }));

    expect(localStorage.getItem(THEME_STORAGE_KEY)).toBe('dark');
    expect(screen.getByRole('radio', { name: 'Koyu' }).getAttribute('aria-checked')).toBe(
      'true'
    );
    expect(screen.getByRole('radio', { name: 'Sistem' }).getAttribute('aria-checked')).toBe(
      'false'
    );
    expect(document.documentElement.classList.contains('dark')).toBe(true);
  });
});
