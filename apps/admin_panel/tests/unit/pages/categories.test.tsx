/**
 * #43 — `app/categories/page.tsx` silme onayı.
 *
 * Kapsam: tarayıcı `confirm()` yerine paylaşılan `Dialog` — silme düğmesi önce
 * diyaloğu açar (istek yok), vazgeçmek satırı korur, onay tek bir `DELETE`
 * gönderir, sonuç sayfanın `role=status` canlı bölgesinden duyurulur ve istek
 * sürerken onay düğmesi devre dışıdır.
 */
import { act, fireEvent, render, screen, waitFor, within } from '@testing-library/react';
import { beforeEach, describe, expect, test, vi } from 'vitest';

const { apiFetchMock } = vi.hoisted(() => ({ apiFetchMock: vi.fn() }));

vi.mock('@/lib/api', () => ({
  apiFetch: apiFetchMock,
  isUnauthorized: () => false,
  uploadFile: vi.fn(),
}));

const { replaceMock } = vi.hoisted(() => ({ replaceMock: vi.fn() }));

vi.mock('next/navigation', () => ({
  useRouter: () => ({ replace: replaceMock, push: vi.fn(), back: vi.fn() }),
}));

import CategoriesPage from '@/app/categories/page';
import LocaleProvider from '@/providers/LocaleProvider';

const apiCategories = [
  {
    id: 'cat-1',
    name: 'Saç',
    iconName: 'content_cut',
    description: 'Kesim ve şekillendirme',
    isActive: true,
    serviceCount: 2,
  },
  {
    id: 'cat-2',
    name: 'Tırnak',
    iconName: 'brush',
    description: null,
    isActive: false,
    serviceCount: 1,
  },
];

const listResponse = { success: true, data: apiCategories };

const renderPage = () =>
  render(
    <LocaleProvider initialMode="tr">
      <CategoriesPage />
    </LocaleProvider>
  );

/** Tablodaki ilk satırın silme düğmesi (mobil kart aynasını dışarıda bırakır). */
const deleteButton = () =>
  within(screen.getByRole('table')).getAllByRole('button', { name: 'Kategoriyi sil' })[0];

const openDialog = async () => {
  await waitFor(() => expect(screen.getByRole('table')).toBeTruthy());
  fireEvent.click(deleteButton());
  return screen.getByRole('dialog', { name: 'Kategoriyi sil' });
};

describe('CategoriesPage — silme onayı (#43)', () => {
  beforeEach(() => {
    apiFetchMock.mockReset();
    replaceMock.mockReset();
  });

  test('silme düğmesi tarayıcı confirm() çağırmaz, diyaloğu açar ve istek göndermez', async () => {
    const confirmSpy = vi.spyOn(window, 'confirm').mockImplementation(() => true);
    apiFetchMock.mockResolvedValue(listResponse);
    renderPage();

    const dialog = await openDialog();

    expect(within(dialog).getByText('Saç')).toBeTruthy();
    expect(confirmSpy).not.toHaveBeenCalled();
    // Yalnız liste isteği: onay öncesi DELETE yok.
    expect(apiFetchMock).toHaveBeenCalledTimes(1);
    expect(apiFetchMock.mock.calls[0][0]).toBe('/categories');
  });

  test('vazgeçmek istek göndermez ve satırı korur', async () => {
    apiFetchMock.mockResolvedValue(listResponse);
    renderPage();

    const dialog = await openDialog();
    fireEvent.click(within(dialog).getByRole('button', { name: 'Vazgeç' }));

    await waitFor(() => expect(screen.queryByRole('dialog')).toBeNull());
    expect(apiFetchMock).toHaveBeenCalledTimes(1);
    expect(within(screen.getByRole('table')).getByText('Saç')).toBeTruthy();
  });

  test('onaylamak tek bir DELETE gönderir, satırı kaldırır ve başarıyı duyurur', async () => {
    apiFetchMock
      .mockResolvedValueOnce(listResponse)
      .mockResolvedValueOnce({ success: true, data: { id: 'cat-1' } });
    renderPage();

    const dialog = await openDialog();
    fireEvent.click(within(dialog).getByRole('button', { name: 'Sil' }));

    await waitFor(() => expect(apiFetchMock).toHaveBeenCalledTimes(2));
    expect(apiFetchMock.mock.calls[1][0]).toBe('/categories/cat-1');
    expect(apiFetchMock.mock.calls[1][1]).toMatchObject({ method: 'DELETE' });

    await waitFor(() => expect(screen.queryByRole('dialog')).toBeNull());
    expect(screen.getByRole('status').textContent).toBe('Saç silindi');
    expect(within(screen.getByRole('table')).queryByText('Saç')).toBeNull();
  });

  test('hata tarayıcı modalı yerine canlı bölgede duyurulur, liste korunur', async () => {
    const alertSpy = vi.spyOn(window, 'alert').mockImplementation(() => undefined);
    apiFetchMock
      .mockResolvedValueOnce(listResponse)
      .mockRejectedValueOnce(new Error('Sunucu hatası'));
    renderPage();

    const dialog = await openDialog();
    fireEvent.click(within(dialog).getByRole('button', { name: 'Sil' }));

    await waitFor(() => expect(screen.getByRole('status').textContent).toBe('Sunucu hatası'));
    expect(alertSpy).not.toHaveBeenCalled();
    expect(screen.getByRole('dialog', { name: 'Kategoriyi sil' })).toBeTruthy();
    expect(within(screen.getByRole('table')).getByText('Saç')).toBeTruthy();
  });

  test('istek sürerken onay düğmesi devre dışıdır: çift tık ikinci DELETE göndermez', async () => {
    let resolveDelete: (value: unknown) => void = () => undefined;
    apiFetchMock
      .mockResolvedValueOnce(listResponse)
      .mockImplementationOnce(
        () =>
          new Promise((resolve) => {
            resolveDelete = resolve;
          })
      );
    renderPage();

    const dialog = await openDialog();
    const confirm = within(dialog).getByRole('button', { name: 'Sil' });

    fireEvent.click(confirm);
    await waitFor(() => expect(apiFetchMock).toHaveBeenCalledTimes(2));
    expect((confirm as HTMLButtonElement).disabled).toBe(true);

    fireEvent.click(confirm);
    fireEvent.click(confirm);
    expect(apiFetchMock).toHaveBeenCalledTimes(2);

    await act(async () => {
      resolveDelete({ success: true, data: { id: 'cat-1' } });
    });
    await waitFor(() => expect(screen.queryByRole('dialog')).toBeNull());
  });
});
