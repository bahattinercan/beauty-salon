/**
 * #26 — `components/shell/RequireAdmin.tsx`: panelin tek oturum/rol kapısı.
 *
 * Kapsam: (a) access token yoksa içerik çizilmez ve `/login`e gidilir,
 * (b) canlı rol `ADMIN` değilse (rolü alınmış oturum) kabuk/gezinme çizilmez ve
 * oturum temizlenir, (c) ADMIN ise çocuklar çizilir.
 *
 * Rol kaynağı bilinçli olarak `/users/me`: login anında localStorage'a yazılan
 * rol kopyası DEĞİL. Test bunu `apiFetch` mock'unun dönüşüyle kanıtlar.
 */
import { beforeEach, describe, expect, test, vi } from 'vitest';
import { render, screen, waitFor } from '@testing-library/react';

const { apiFetchMock } = vi.hoisted(() => ({ apiFetchMock: vi.fn() }));
vi.mock('@/lib/api', () => ({ apiFetch: apiFetchMock, uploadFile: vi.fn() }));

import RequireAdmin from '@/components/shell/RequireAdmin';
import ThemeProvider from '@/providers/ThemeProvider';
import LocaleProvider from '@/providers/LocaleProvider';

const redirects: string[] = [];

function renderGuard() {
  return render(
    <LocaleProvider initialMode="tr">
      <ThemeProvider>
        <RequireAdmin>
          <p>admin içeriği</p>
        </RequireAdmin>
      </ThemeProvider>
    </LocaleProvider>
  );
}

beforeEach(() => {
  apiFetchMock.mockReset();
  localStorage.clear();
  redirects.length = 0;
  // `redirectToLogin` tam sayfa yönlendirme yapar; jsdom'da yakalanır.
  Object.defineProperty(window, 'location', {
    configurable: true,
    value: { replace: (url: string) => redirects.push(url) },
  });
});

describe('RequireAdmin — oturum yok', () => {
  test('içerik çizilmez, /login`e yönlendirilir, admin isteği atılmaz', async () => {
    renderGuard();

    await waitFor(() => expect(redirects).toEqual(['/login']));
    expect(screen.queryByText('admin içeriği')).toBeNull();
    expect(apiFetchMock).not.toHaveBeenCalled();
  });
});

describe('RequireAdmin — rol canlı doğrulanır', () => {
  test('ADMIN olmayan oturum içeriği görmez ve oturum temizlenir', async () => {
    localStorage.setItem('access_token', 'tok');
    localStorage.setItem('refresh_token', 'ref');
    localStorage.setItem('user', JSON.stringify({ role: 'ADMIN' })); // eski kopya: yok sayılır
    apiFetchMock.mockResolvedValue({ data: { role: 'USER' } });

    renderGuard();

    await waitFor(() => expect(redirects).toEqual(['/login']));
    expect(screen.queryByText('admin içeriği')).toBeNull();
    expect(localStorage.getItem('access_token')).toBeNull();
    expect(localStorage.getItem('refresh_token')).toBeNull();
    expect(apiFetchMock).toHaveBeenCalledWith('/users/me');
  });

  test('ADMIN rolü doğrulanınca içerik çizilir', async () => {
    localStorage.setItem('access_token', 'tok');
    apiFetchMock.mockResolvedValue({ data: { role: 'ADMIN' } });

    renderGuard();

    expect(await screen.findByText('admin içeriği')).toBeTruthy();
    expect(redirects).toEqual([]);
  });

  test('ağ/500 hatasında yönetici kilitlenmez (yetkinin son sözü API`de)', async () => {
    localStorage.setItem('access_token', 'tok');
    apiFetchMock.mockRejectedValue(new Error('Sunucu hatası'));

    renderGuard();

    expect(await screen.findByText('admin içeriği')).toBeTruthy();
    expect(redirects).toEqual([]);
  });
});
