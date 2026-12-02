/**
 * AP-004 — `components/shell/AppShell.tsx`
 *
 * Kapsam: kabuğun iki modu. `/login` **yalın** modda render edilir (ray, pill nav
 * ve çekmece yok — giriş ekranında gezinme sızdırmamalı); diğer yollarda
 * `SideRail` + `BottomPillNav` + `MobileDrawer` birlikte kurulur ve header'daki
 * "Menüyü aç" düğmesi çekmeceyi açar (`aria-expanded` senkron kalır).
 *
 * `next/navigation` ve `@/providers/DashboardProvider` bu testte mock'lanır:
 * gerçek provider mount'ta `/admin/dashboard` çağrısı yapar (ağ yok kuralı).
 * `src/**` değişmez.
 */
import { describe, expect, test, vi } from 'vitest';
import { render, screen, waitFor } from '@testing-library/react';
import userEvent from '@testing-library/user-event';

const navState = vi.hoisted(() => ({ pathname: '/' }));
const { apiFetchMock } = vi.hoisted(() => ({ apiFetchMock: vi.fn() }));
vi.mock('next/navigation', () => ({
  usePathname: () => navState.pathname,
  useRouter: () => ({ push: vi.fn(), replace: vi.fn(), back: vi.fn() }),
}));

// #26: kabuk artık `RequireAdmin` ile sarılı; rol canlı `GET /users/me`den okunur.
vi.mock('@/lib/api', () => ({ apiFetch: apiFetchMock, uploadFile: vi.fn() }));

vi.mock('@/providers/DashboardProvider', () => ({
  DashboardProvider: ({ children }: { children: React.ReactNode }) => <>{children}</>,
  useDashboard: () => ({ data: null, loading: false, error: null, refetch: () => {} }),
}));

import AppShell from '@/components/shell/AppShell';
import ThemeProvider from '@/providers/ThemeProvider';
import LocaleProvider from '@/providers/LocaleProvider';

/** Türkçe metin assert'leri için dil `initialMode="tr"` ile sabitlenir (jsdom dili en-US). */
function renderShell(children: React.ReactNode = <p>sayfa içeriği</p>) {
  return render(
    <LocaleProvider initialMode="tr">
      <ThemeProvider>
        <AppShell>{children}</AppShell>
      </ThemeProvider>
    </LocaleProvider>
  );
}

/**
 * Panel modu: guard geçmeden kabuk basılmaz (#26). Oturum + ADMIN rolü kurulur ve
 * rayın görünmesi beklenir.
 */
async function renderAdminShell(children: React.ReactNode = <p>sayfa içeriği</p>) {
  localStorage.setItem('access_token', 'tok-test');
  apiFetchMock.mockReset();
  apiFetchMock.mockResolvedValue({ data: { role: 'ADMIN' } });
  const utils = renderShell(children);
  await screen.findByRole('complementary');
  return utils;
}

describe('AppShell — /login yalın modu', () => {
  test('giriş yolunda yalnız main basılır; gezinme ve çekmece yoktur', () => {
    navState.pathname = '/login';
    renderShell(<p>giriş formu</p>);

    expect(screen.queryByRole('navigation')).toBeNull();
    expect(screen.queryByRole('complementary')).toBeNull();
    expect(screen.queryByRole('button', { name: 'Menüyü aç' })).toBeNull();
    expect(screen.queryByRole('dialog')).toBeNull();

    const main = screen.getByRole('main');
    expect(main.className).toContain('bg-background');
    expect(screen.getByText('giriş formu')).toBeTruthy();
    expect(main.contains(screen.getByText('giriş formu'))).toBe(true);
  });
});

describe('AppShell — panel modu', () => {
  test('sol ray, alt pill nav ve header aynı anda kurulur', async () => {
    navState.pathname = '/';
    await renderAdminShell();

    expect(screen.getByRole('complementary')).toBeTruthy();
    expect(screen.getByRole('navigation', { name: 'Ana gezinme' })).toBeTruthy();
    expect(screen.getByRole('navigation', { name: 'Hızlı gezinme' })).toBeTruthy();
    expect(screen.getByRole('button', { name: 'Menüyü aç' })).toBeTruthy();
  });

  test('children main içinde render edilir', async () => {
    navState.pathname = '/salons';
    await renderAdminShell(<p>salon listesi</p>);
    const main = screen.getByRole('main');
    expect(main.contains(screen.getByText('salon listesi'))).toBe(true);
  });

  test('oturum yokken kabuk ve gezinme çizilmez (#26)', async () => {
    navState.pathname = '/users';
    localStorage.removeItem('access_token');
    Object.defineProperty(window, 'location', {
      configurable: true,
      value: { replace: vi.fn() },
    });
    apiFetchMock.mockReset();
    renderShell();

    await waitFor(() => expect(apiFetchMock).not.toHaveBeenCalled());
    expect(screen.queryByRole('complementary')).toBeNull();
    expect(screen.queryByRole('navigation', { name: 'Ana gezinme' })).toBeNull();
    expect(screen.queryByText('sayfa içeriği')).toBeNull();
  });

  test('"Menüyü aç" çekmeceyi açar ve aria-expanded senkronlanır', async () => {
    navState.pathname = '/';
    const user = userEvent.setup();
    await renderAdminShell();

    const trigger = screen.getByRole('button', { name: 'Menüyü aç' });
    expect(trigger.getAttribute('aria-expanded')).toBe('false');
    expect(screen.queryByRole('dialog', { name: 'Gezinme menüsü' })).toBeNull();

    await user.click(trigger);

    expect(
      screen.getByRole('button', { name: 'Menüyü aç' }).getAttribute('aria-expanded')
    ).toBe('true');
    expect(screen.getByRole('dialog', { name: 'Gezinme menüsü' })).toBeTruthy();
  });

  test('çekmecedeki X düğmesi çekmeceyi kapatır (aria-expanded geri döner)', async () => {
    navState.pathname = '/';
    const user = userEvent.setup();
    await renderAdminShell();

    await user.click(screen.getByRole('button', { name: 'Menüyü aç' }));
    await user.click(screen.getByRole('button', { name: 'Kapat' }));

    expect(screen.queryByRole('dialog', { name: 'Gezinme menüsü' })).toBeNull();
    expect(
      screen.getByRole('button', { name: 'Menüyü aç' }).getAttribute('aria-expanded')
    ).toBe('false');
  });
});
