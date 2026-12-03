/**
 * AP-011 — `app/users/page.tsx`
 *
 * Kapsam: Kullanıcı Yönetimi sayfasının görünen metinleri (`pages.users.*`) ve
 * `createdAt` tarih biçimlendirmesi aktif `locale` ile çalışır:
 *  - `initialMode="tr"` iken Türkçe başlık/etiketler ve `20 Eylül 2026`,
 *  - `initialMode="en"` iken İngilizce başlık/etiketler ve `September 20, 2026`.
 */
import { act, fireEvent, render, screen, waitFor, within } from '@testing-library/react';
import { beforeEach, describe, expect, test, vi } from 'vitest';

const { apiFetchMock } = vi.hoisted(() => ({ apiFetchMock: vi.fn() }));

vi.mock('@/lib/api', () => ({ apiFetch: apiFetchMock, uploadFile: vi.fn() }));

import UsersPage from '@/app/users/page';
import LocaleProvider from '@/providers/LocaleProvider';
import type { UserRole } from '@/lib/enums';

const apiUsers = [
  {
    id: 'user-1',
    fullName: 'Zeynep Kaya',
    email: 'zeynep@test.com',
    phone: '+90 532 000 00 00',
    role: 'SALON_OWNER' as const,
    isActive: true,
    isVerified: true,
    createdAt: '2026-09-20T08:30:00.000Z',
  },
];

describe('UsersPage i18n ve tarih biçimlendirmesi', () => {
  beforeEach(() => {
    apiFetchMock.mockReset();
    apiFetchMock.mockResolvedValue({
      success: true,
      data: {
        data: apiUsers,
        meta: { total: 1, page: 1, limit: 10, totalPages: 1 },
      },
    });
  });

  test('tr modunda Türkçe metinler ve Türkçe uzun tarih basılır', async () => {
    render(
      <LocaleProvider initialMode="tr">
        <UsersPage />
      </LocaleProvider>
    );

    await waitFor(() => expect(apiFetchMock).toHaveBeenCalledTimes(1));
    expect(screen.getByRole('heading', { name: 'Kullanıcı Yönetimi' })).toBeTruthy();
    expect(screen.getByText('1 kullanıcı')).toBeTruthy();

    const table = screen.getByRole('table');
    expect(within(table).getByText('Zeynep Kaya')).toBeTruthy();
    expect(within(table).getByText('Salon Sahibi')).toBeTruthy();
    expect(within(table).getByText('20 Eylül 2026')).toBeTruthy();
    expect(within(table).queryByText('September 20, 2026')).toBeNull();
  });

  test('en modunda İngilizce metinler ve İngilizce uzun tarih basılır', async () => {
    render(
      <LocaleProvider initialMode="en">
        <UsersPage />
      </LocaleProvider>
    );

    await waitFor(() => expect(apiFetchMock).toHaveBeenCalledTimes(1));
    expect(screen.getByRole('heading', { name: 'User Management' })).toBeTruthy();
    // AP-011 K4: tek kayıtta EN çoğul varyantı (`pages.users.subtitle_one`) devreye girer.
    expect(screen.getByText('1 user')).toBeTruthy();

    const table = screen.getByRole('table');
    expect(within(table).getByText('Zeynep Kaya')).toBeTruthy();
    expect(within(table).getByText('Salon Owner')).toBeTruthy();
    expect(within(table).getByText('September 20, 2026')).toBeTruthy();
    expect(within(table).queryByText('20 Eylül 2026')).toBeNull();
  });
});

/**
 * #28 — arama ve rol filtresi SUNUCUDA uygulanır. Kapsam: istek parametreleri
 * (`search`, `role`, `page`), filtre değişiminde sayfanın 1'e dönmesi, sunucunun
 * döndürdüğü satırların istemcide yeniden süzülmemesi (aksi halde sayfa 1 dışındaki
 * kullanıcı "yok" görünür) ve başlıktaki sayının filtrelenmiş kümeyle eşleşmesi.
 */
describe('UsersPage — sunucu tarafı filtreleme (#28)', () => {
  interface Row {
    id: string;
    fullName: string;
    email: string;
    phone: string | null;
    role: UserRole;
    isActive: boolean;
    isVerified: boolean;
    createdAt: string;
  }

  function makeUser(id: string, fullName: string, role: UserRole = 'CUSTOMER'): Row {
    return {
      id,
      fullName,
      email: `${id}@test.com`,
      phone: null,
      role,
      isActive: true,
      isVerified: true,
      createdAt: '2026-09-20T08:30:00.000Z',
    };
  }

  const page = (rows: Row[], meta: { total: number; page: number; limit: number; totalPages: number }) => ({
    success: true,
    data: { data: rows, meta },
  });

  const lastUrl = () => String(apiFetchMock.mock.calls[apiFetchMock.mock.calls.length - 1][0]);

  test('arama terimi istek parametresi olur ve sayfayı 1e döndürür', async () => {
    apiFetchMock.mockResolvedValue(page([makeUser('u1', 'Elif Şahin')], { total: 1, page: 1, limit: 10, totalPages: 1 }));
    render(
      <LocaleProvider initialMode="tr">
        <UsersPage />
      </LocaleProvider>
    );
    await waitFor(() => expect(apiFetchMock).toHaveBeenCalledTimes(1));
    expect(lastUrl()).toBe('/users?page=1&limit=10');

    fireEvent.change(screen.getByLabelText('Kullanıcı ara'), { target: { value: 'elif' } });

    await waitFor(() => expect(apiFetchMock).toHaveBeenCalledTimes(2), { timeout: 3000 });
    expect(lastUrl()).toBe('/users?page=1&limit=10&search=elif');
  });

  test('rol sekmesi istek parametresi olur ve sayfayı 1e döndürür', async () => {
    apiFetchMock.mockResolvedValue(page([makeUser('u1', 'Sayfa Bir')], { total: 55, page: 1, limit: 10, totalPages: 6 }));
    render(
      <LocaleProvider initialMode="tr">
        <UsersPage />
      </LocaleProvider>
    );
    await waitFor(() => expect(apiFetchMock).toHaveBeenCalledTimes(1));

    // Sayfa 2'ye geç: filtre değişimi bu sayfayı 1'e geri getirmeli.
    fireEvent.click(screen.getByRole('button', { name: 'Sonraki sayfa' }));
    await waitFor(() => expect(lastUrl()).toContain('page=2'));

    fireEvent.click(screen.getByRole('tab', { name: 'Salon Sahipleri' }));
    await waitFor(() => expect(lastUrl()).toContain('role=SALON_OWNER'));
    expect(lastUrl()).toBe('/users?page=1&limit=10&role=SALON_OWNER');
  });

  test('sunucunun döndürdüğü satırlar istemcide yeniden süzülmez', async () => {
    // Sunucu, arama metnini içermeyen satırı döndürür: istemci `.filter()` kalsaydı
    // satır gizlenir ve kullanıcı "bulunamadı" sanırdı (asıl hata buydu).
    apiFetchMock
      .mockResolvedValueOnce(
        page([makeUser('u1', 'Sayfa Bir Kullanıcı')], { total: 3, page: 1, limit: 10, totalPages: 1 })
      )
      .mockResolvedValueOnce(
        page([makeUser('u9', 'Başka Sayfadaki Kullanıcı')], { total: 1, page: 1, limit: 10, totalPages: 1 })
      );

    render(
      <LocaleProvider initialMode="tr">
        <UsersPage />
      </LocaleProvider>
    );
    await waitFor(() =>
      expect(within(screen.getByRole('table')).getByText('Sayfa Bir Kullanıcı')).toBeTruthy()
    );

    fireEvent.change(screen.getByLabelText('Kullanıcı ara'), { target: { value: 'zeynep' } });

    await waitFor(
      () =>
        expect(within(screen.getByRole('table')).getByText('Başka Sayfadaki Kullanıcı')).toBeTruthy(),
      { timeout: 3000 }
    );
    expect(within(screen.getByRole('table')).queryByText('Sayfa Bir Kullanıcı')).toBeNull();
    // Başlıktaki sayı API'nin filtrelenmiş `meta.total` değeridir.
    expect(screen.getByText('1 kullanıcı')).toBeTruthy();
  });

  test('sayfalama filtrelenmiş kümenin sayısını yansıtır', async () => {
    apiFetchMock.mockResolvedValue(
      page([makeUser('u1', 'Müşteri Bir'), makeUser('u2', 'Müşteri İki')], {
        total: 12,
        page: 1,
        limit: 10,
        totalPages: 2,
      })
    );
    render(
      <LocaleProvider initialMode="tr">
        <UsersPage />
      </LocaleProvider>
    );
    await waitFor(() => expect(apiFetchMock).toHaveBeenCalledTimes(1));

    fireEvent.click(screen.getByRole('tab', { name: 'Müşteriler' }));

    await waitFor(() => expect(screen.getByText('Sayfa 1 / 2')).toBeTruthy());
    expect(lastUrl()).toContain('role=CUSTOMER');
  });

  test('filtre sonucu boşsa "kullanıcı bulunamadı" boş durumu basılır', async () => {
    apiFetchMock
      .mockResolvedValueOnce(
        page([makeUser('u1', 'Dolu Sayfa')], { total: 1, page: 1, limit: 10, totalPages: 1 })
      )
      .mockResolvedValueOnce(page([], { total: 0, page: 1, limit: 10, totalPages: 0 }));

    render(
      <LocaleProvider initialMode="tr">
        <UsersPage />
      </LocaleProvider>
    );
    await waitFor(() =>
      expect(within(screen.getByRole('table')).getByText('Dolu Sayfa')).toBeTruthy()
    );

    fireEvent.change(screen.getByLabelText('Kullanıcı ara'), { target: { value: 'yok' } });

    await waitFor(() => expect(screen.getByText('Kullanıcı bulunamadı')).toBeTruthy(), {
      timeout: 3000,
    });
    expect(screen.getByText('0 kullanıcı')).toBeTruthy();
  });
});

/**
 * #30 — durum değiştirme (pasife alma/aktifleştirme) ONAY ister ve sonucunu
 * sayfanın canlı bölgesinden duyurur. Kapsam: diyalog açılışı, vazgeçmenin istek
 * göndermemesi, onayın tam bir `PATCH` göndermesi, hatanın `role=status`
 * bölgesinde görünmesi ve istek sürerken çift tıkla ikinci istek atılmaması.
 */
describe('UsersPage — durum değiştirme onayı (#30)', () => {
  const activeUser = {
    id: 'user-1',
    fullName: 'Zeynep Kaya',
    email: 'zeynep@test.com',
    phone: '+90 532 000 00 00',
    role: 'CUSTOMER' as const,
    isActive: true,
    isVerified: true,
    createdAt: '2026-09-20T08:30:00.000Z',
  };

  const listResponse = {
    success: true,
    data: { data: [activeUser], meta: { total: 1, page: 1, limit: 10, totalPages: 1 } },
  };

  const renderPage = () =>
    render(
      <LocaleProvider initialMode="tr">
        <UsersPage />
      </LocaleProvider>
    );

  const rowButton = () =>
    within(screen.getByRole('table')).getByRole('button', { name: 'Pasife al' });

  const openDialog = async () => {
    await waitFor(() => expect(screen.getByRole('table')).toBeTruthy());
    fireEvent.click(rowButton());
    return screen.getByRole('dialog', { name: 'Hesabı pasife al' });
  };

  beforeEach(() => {
    apiFetchMock.mockReset();
  });

  test('düğme önce onay diyaloğu açar ve PATCH göndermez', async () => {
    apiFetchMock.mockResolvedValue(listResponse);
    renderPage();

    const dialog = await openDialog();

    expect(within(dialog).getByText('Zeynep Kaya')).toBeTruthy();
    // Yalnız liste isteği: onay öncesi hiçbir PATCH yok.
    expect(apiFetchMock).toHaveBeenCalledTimes(1);
    expect(apiFetchMock.mock.calls[0][0]).toBe('/users?page=1&limit=10');
  });

  test('vazgeçmek istek göndermez ve satırı değiştirmez', async () => {
    apiFetchMock.mockResolvedValue(listResponse);
    renderPage();

    const dialog = await openDialog();
    fireEvent.click(within(dialog).getByRole('button', { name: 'Vazgeç' }));

    await waitFor(() => expect(screen.queryByRole('dialog')).toBeNull());
    expect(apiFetchMock).toHaveBeenCalledTimes(1);
    // Satır hâlâ "aktif": düğme pasife alma eylemini gösteriyor.
    expect(rowButton()).toBeTruthy();
  });

  test('onaylamak tek bir PATCH gönderir ve başarıyı canlı bölgeden duyurur', async () => {
    apiFetchMock
      .mockResolvedValueOnce(listResponse)
      .mockResolvedValueOnce({ success: true, data: { id: activeUser.id, isActive: false } });
    renderPage();

    const dialog = await openDialog();
    fireEvent.click(within(dialog).getByRole('button', { name: 'Pasife al' }));

    await waitFor(() => expect(apiFetchMock).toHaveBeenCalledTimes(2));
    expect(apiFetchMock.mock.calls[1][0]).toBe('/users/user-1/toggle-active');
    expect(apiFetchMock.mock.calls[1][1]).toMatchObject({ method: 'PATCH' });

    await waitFor(() => expect(screen.queryByRole('dialog')).toBeNull());
    expect(screen.getByRole('status').textContent).toBe('Zeynep Kaya pasife alındı');
    // Satır artık "Aktifleştir" eylemini gösterir.
    expect(
      within(screen.getByRole('table')).getByRole('button', { name: 'Aktifleştir' })
    ).toBeTruthy();
  });

  test('hata alert() yerine canlı bölgede duyurulur', async () => {
    const alertSpy = vi.spyOn(window, 'alert').mockImplementation(() => undefined);
    apiFetchMock
      .mockResolvedValueOnce(listResponse)
      .mockRejectedValueOnce(new Error('Sunucu hatası'));
    renderPage();

    const dialog = await openDialog();
    fireEvent.click(within(dialog).getByRole('button', { name: 'Pasife al' }));

    await waitFor(() => expect(screen.getByRole('status').textContent).toBe('Sunucu hatası'));
    expect(alertSpy).not.toHaveBeenCalled();
    // Diyalog açık kalır: kullanıcı tekrar deneyebilir.
    expect(screen.getByRole('dialog', { name: 'Hesabı pasife al' })).toBeTruthy();
  });

  test('istek sürerken onay düğmesi devre dışıdır: çift tık ikinci istek göndermez', async () => {
    let resolvePatch: (value: unknown) => void = () => undefined;
    apiFetchMock
      .mockResolvedValueOnce(listResponse)
      .mockImplementationOnce(
        () =>
          new Promise((resolve) => {
            resolvePatch = resolve;
          })
      );
    renderPage();

    const dialog = await openDialog();
    const confirm = within(dialog).getByRole('button', { name: 'Pasife al' });

    fireEvent.click(confirm);
    await waitFor(() => expect(apiFetchMock).toHaveBeenCalledTimes(2));
    expect((confirm as HTMLButtonElement).disabled).toBe(true);

    fireEvent.click(confirm);
    fireEvent.click(confirm);
    expect(apiFetchMock).toHaveBeenCalledTimes(2);

    await act(async () => {
      resolvePatch({ success: true, data: { id: activeUser.id, isActive: false } });
    });
    await waitFor(() => expect(screen.queryByRole('dialog')).toBeNull());
  });
});
