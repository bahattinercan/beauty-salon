/**
 * AP i18n — `app/settings/page.tsx`
 *
 * Kapsam: Ayarlar sayfasının dil kartı ve çeviri sözleşmesi —
 *  (a) üç seçenekli dil Select'i `system` ile açılır,
 *  (b) seçim ANINDA uygulanır (başlık/etiketler aktif dile döner),
 *  (c) Kaydet, PUT gövdesine `language: mode` ekler (diğer alanlar korunur),
 *  (d) sunucudaki `language` yalnızca yerel tercih YOKKEN uygulanır,
 *  (e) yerel tercih varsa sunucu değeri onu ezmez.
 *
 * `@/lib/api` mock'lanır (ağ yok). `LocaleProvider`, jsdom'un 'en-US' dilini
 * sabitlemek için `initialMode` ile kullanılır.
 */
import { render, screen, waitFor } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { beforeEach, describe, expect, test, vi } from 'vitest';

const { apiFetchMock } = vi.hoisted(() => ({ apiFetchMock: vi.fn() }));

vi.mock('@/lib/api', async (importOriginal) => {
  const actual = await importOriginal<typeof import('@/lib/api')>();
  return { ...actual, apiFetch: apiFetchMock };
});

import SettingsPage from '@/app/settings/page';
import LocaleProvider from '@/providers/LocaleProvider';
import ThemeProvider from '@/providers/ThemeProvider';
import { LOCALE_STORAGE_KEY, type LocaleMode } from '@/lib/i18n';

const serverSettings = (overrides: Record<string, unknown> = {}) => ({
  platformName: 'Beauty Salon',
  contactEmail: 'destek@beautysalon.com',
  supportPhone: '+90 212 000 00 00',
  maxLoginAttempts: 5,
  tokenDuration: '30',
  rateLimitingEnabled: true,
  emailNotificationsEnabled: true,
  newSalonNotificationsEnabled: true,
  newReviewNotificationsEnabled: true,
  maintenanceModeEnabled: false,
  language: 'system',
  ...overrides,
});

/** GET ve PUT aynı sahte gövdeyi döner; PUT gövdesi ayrıca assert edilir. */
function mockApi(settings: Record<string, unknown> = serverSettings()) {
  apiFetchMock.mockImplementation(() => Promise.resolve({ success: true, data: settings }));
}

/**
 * `initialMode` verilirse localStorage'a da yazılır: sunucudaki `language`
 * yalnız yerel tercih yokken uygulandığı için testin dili deterministik kalır.
 */
function renderPage(initialMode?: LocaleMode) {
  if (initialMode) localStorage.setItem(LOCALE_STORAGE_KEY, initialMode);
  return render(
    <LocaleProvider initialMode={initialMode}>
      <ThemeProvider>
        <SettingsPage />
      </ThemeProvider>
    </LocaleProvider>
  );
}

/** Dil Select'i: etiketi aktif dile göre 'Dil' / 'Language' olur. */
function languageSelect(): HTMLSelectElement {
  return screen.getByRole('combobox', { name: /^(Dil|Language)$/ }) as HTMLSelectElement;
}

/**
 * #27: form yalnız `GET /settings` BAŞARILI olduktan sonra çizilir; bu yüzden
 * formu okuyan testler önce dil Select'inin görünmesini bekler.
 */
async function renderReadyPage(initialMode?: LocaleMode) {
  const utils = renderPage(initialMode);
  await screen.findByRole('combobox', { name: /^(Dil|Language)$/ });
  return utils;
}

function lastPutBody(): Record<string, unknown> {
  const putCall = apiFetchMock.mock.calls.find(
    ([, options]) => (options as RequestInit | undefined)?.method === 'PUT'
  );
  expect(putCall).toBeTruthy();
  const [, options] = putCall as [string, RequestInit];
  return JSON.parse(String(options.body)) as Record<string, unknown>;
}

beforeEach(() => {
  apiFetchMock.mockReset();
});

describe('Ayarlar — dil kartı', () => {
  test('üç seçenekle render edilir ve varsayılan mod "system"dir', async () => {
    // Varsayılan mod 'system'tir; seçenek metinleri aktif dile göre basılır.
    // Test paketinin varsayılan dili Türkçe olduğu için burada tarayıcı dili
    // açıkça 'en-US' sabitlenir (depolama tercihi YAZILMAZ: mod 'system' kalsın).
    Object.defineProperty(window.navigator, 'language', {
      configurable: true,
      get: () => 'en-US',
    });
    mockApi();
    await renderReadyPage();

    const select = languageSelect();
    await waitFor(() => expect(select.value).toBe('system'));
    expect(Array.from(select.options).map((o) => o.value)).toEqual(['system', 'tr', 'en']);
    expect(Array.from(select.options).map((o) => o.textContent)).toEqual([
      'System language',
      'Turkish',
      'English',
    ]);
  });

  test('Türkçe arayüzde seçenek etiketleri Türkçedir', async () => {
    mockApi();
    await renderReadyPage('tr');

    const select = languageSelect();
    expect(Array.from(select.options).map((o) => o.textContent)).toEqual([
      'Sistem dili',
      'Türkçe',
      'English',
    ]);
    expect(screen.getByText('Dil tercihi bu tarayıcıda saklanır ve sunucu ayarlarına da yazılır.')).toBeTruthy();
  });
});

describe('Ayarlar — dil seçimi anında uygulanır', () => {
  test('"en" seçilince başlık ve alan etiketleri İngilizceye döner', async () => {
    mockApi();
    const user = userEvent.setup();
    await renderReadyPage('tr');

    expect(screen.getByRole('heading', { name: 'Ayarlar' })).toBeTruthy();
    expect(screen.getByText('Platform adı')).toBeTruthy();

    await user.selectOptions(languageSelect(), 'en');

    expect(screen.getByRole('heading', { name: 'Settings' })).toBeTruthy();
    expect(screen.getByText('Platform name')).toBeTruthy();
    expect(screen.queryByText('Platform adı')).toBeNull();
    expect(localStorage.getItem(LOCALE_STORAGE_KEY)).toBe('en');
    expect(document.documentElement.lang).toBe('en');
  });

  test('dil değişimi yükleme isteğini TEKRARLAMAZ (form sıfırlanmaz)', async () => {
    mockApi();
    const user = userEvent.setup();
    renderPage('tr');

    await waitFor(() => expect(apiFetchMock).toHaveBeenCalledTimes(1));
    await user.selectOptions(languageSelect(), 'en');

    expect(apiFetchMock).toHaveBeenCalledTimes(1);
  });
});

describe('Ayarlar — kaydetme', () => {
  test('PUT gövdesinde language:"en" ve diğer ayarlar yer alır', async () => {
    mockApi();
    const user = userEvent.setup();
    await renderReadyPage('tr');

    await user.selectOptions(languageSelect(), 'en');
    await user.click(screen.getByRole('button', { name: 'Save settings' }));

    await waitFor(() => expect(lastPutBody().language).toBe('en'));
    const body = lastPutBody();
    expect(body.platformName).toBe('Beauty Salon');
    expect(body.maxLoginAttempts).toBe(5);
    expect(body.tokenDuration).toBe('30');
    expect(body.maintenanceModeEnabled).toBe(false);
    // Görünüm tercihi sunucuya gönderilmez (tema bu tarayıcıda kalır).
    expect(body).not.toHaveProperty('theme');
  });

  test('başarılı kayıt bildirimi aktif dilde gösterilir', async () => {
    mockApi();
    const user = userEvent.setup();
    await renderReadyPage('tr');

    await user.click(screen.getByRole('button', { name: 'Ayarları kaydet' }));

    expect(await screen.findByRole('status')).toBeTruthy();
    expect(screen.getByText('Ayarlar başarıyla kaydedildi.')).toBeTruthy();
  });
});

describe('Ayarlar — sunucu dili senkronu', () => {
  test('yerel tercih yokken GET /settings language:"en" modu "en" yapar', async () => {
    mockApi(serverSettings({ language: 'en' }));
    renderPage();

    await waitFor(() => expect(languageSelect().value).toBe('en'));
    expect(screen.getByRole('heading', { name: 'Settings' })).toBeTruthy();
    expect(localStorage.getItem(LOCALE_STORAGE_KEY)).toBe('en');
    expect(document.documentElement.lang).toBe('en');
  });

  test('yerel tercih varsa sunucu değeri onu EZMEZ', async () => {
    localStorage.setItem(LOCALE_STORAGE_KEY, 'tr');
    mockApi(serverSettings({ language: 'en' }));
    renderPage();

    await waitFor(() => expect(apiFetchMock).toHaveBeenCalledTimes(1));
    expect(languageSelect().value).toBe('tr');
    expect(screen.getByRole('heading', { name: 'Ayarlar' })).toBeTruthy();
  });

  test('sunucu geçersiz dil dönerse mod değişmez', async () => {
    mockApi(serverSettings({ language: 'klingon' }));
    renderPage('tr');

    await waitFor(() => expect(apiFetchMock).toHaveBeenCalledTimes(1));
    expect(languageSelect().value).toBe('tr');
  });
});

/* ---------------- #27: yükleme başarısızken kaydetmek imkânsız ---------------- */

describe('Ayarlar — yükleme kapısı (#27)', () => {
  test('GET /settings başarısızsa hata durumu çizilir, form ve Kaydet yoktur', async () => {
    apiFetchMock.mockRejectedValueOnce(new Error('Sunucuya ulaşılamadı'));
    renderPage('tr');

    expect(await screen.findByText('Sunucuya ulaşılamadı')).toBeTruthy();
    // Hiçbir alan düzenlenemez: varsayılanlar ekranda bile yok.
    expect(screen.queryByLabelText('Platform adı')).toBeNull();
    expect(screen.queryByRole('combobox', { name: /^(Dil|Language)$/ })).toBeNull();
    // Kaydet yolu kapalı: ne üst ne alt düğme var.
    expect(screen.queryByRole('button', { name: 'Kaydet' })).toBeNull();
    expect(screen.queryByRole('button', { name: 'Ayarları kaydet' })).toBeNull();
    // PUT hiç denenmez (tek çağrı: başarısız GET).
    expect(apiFetchMock).toHaveBeenCalledTimes(1);
    expect(apiFetchMock.mock.calls.every(([, options]) => options?.method !== 'PUT')).toBe(true);
  });

  test('yeniden dene başarılı olursa gerçek değerler yüklenir ve form açılır', async () => {
    apiFetchMock
      .mockRejectedValueOnce(new Error('Sunucuya ulaşılamadı'))
      .mockResolvedValueOnce({
        success: true,
        data: serverSettings({ platformName: 'Gerçek Platform', maxLoginAttempts: 9 }),
      });
    const user = userEvent.setup();
    renderPage('tr');

    await screen.findByText('Sunucuya ulaşılamadı');
    await user.click(screen.getByRole('button', { name: 'Yeniden dene' }));

    // Zorunlu alanların etiketi " *" taşır (#31/#44): etiket regex ile aranır.
    const platformInput = (await screen.findByLabelText(/Platform adı/)) as HTMLInputElement;
    expect(platformInput.value).toBe('Gerçek Platform');
    expect((screen.getByLabelText(/Maksimum giriş denemesi/) as HTMLInputElement).value).toBe('9');
    expect(screen.getByRole('button', { name: 'Ayarları kaydet' })).toBeTruthy();
    expect(screen.queryByText('Sunucuya ulaşılamadı')).toBeNull();
  });

  test('PUT başarısızsa API mesajı gösterilir (genel anahtar değil)', async () => {
    const { ApiError } = await import('@/lib/api');
    apiFetchMock.mockImplementation((path: string, options?: RequestInit) => {
      if (options?.method === 'PUT') {
        return Promise.reject(new ApiError(400, 'maxLoginAttempts 1 ile 10 arasında olmalı'));
      }
      return Promise.resolve({ success: true, data: serverSettings() });
    });
    const user = userEvent.setup();
    await renderReadyPage('tr');

    await user.click(screen.getByRole('button', { name: 'Ayarları kaydet' }));

    expect(await screen.findByText('maxLoginAttempts 1 ile 10 arasında olmalı')).toBeTruthy();
    expect(screen.queryByText('Ayarlar kaydedilirken bir hata oluştu.')).toBeNull();
  });
});

/* ---------------- #44: doğrulama — geçersiz form PUT atmaz ---------------- */

describe('Ayarlar — kaydetme doğrulaması (#44)', () => {
  const putCalls = () =>
    apiFetchMock.mock.calls.filter(
      ([, options]) => (options as RequestInit | undefined)?.method === 'PUT'
    );

  test('boş platform adı: PUT atılmaz, alan hatası kontrole bağlanır', async () => {
    mockApi();
    const user = userEvent.setup();
    await renderReadyPage('tr');

    const name = screen.getByLabelText(/Platform adı/) as HTMLInputElement;
    await user.clear(name);
    await user.click(screen.getByRole('button', { name: 'Ayarları kaydet' }));

    expect(await screen.findByText('Platform adı zorunludur')).toBeTruthy();
    expect(putCalls()).toHaveLength(0);
    expect(name.getAttribute('aria-invalid')).toBe('true');
    expect(document.getElementById(name.getAttribute('aria-describedby') ?? '')?.textContent).toBe(
      'Platform adı zorunludur'
    );
    // Odak ilk hatalı alana gider: kullanıcı hatayı hemen görür.
    expect(document.activeElement).toBe(name);
  });

  test('geçersiz e-posta: PUT atılmaz, alan hatası gösterilir', async () => {
    mockApi();
    const user = userEvent.setup();
    await renderReadyPage('tr');

    const email = screen.getByLabelText(/İletişim e-postası/) as HTMLInputElement;
    await user.clear(email);
    await user.type(email, 'destek@');
    await user.click(screen.getByRole('button', { name: 'Ayarları kaydet' }));

    expect(await screen.findByText('Geçerli bir e-posta adresi giriniz')).toBeTruthy();
    expect(putCalls()).toHaveLength(0);
    expect(email.getAttribute('aria-invalid')).toBe('true');
  });

  test('boşaltılan giriş denemesi: PUT atılmaz, NaN/null gönderilmez', async () => {
    mockApi();
    const user = userEvent.setup();
    await renderReadyPage('tr');

    const attempts = screen.getByLabelText(/Maksimum giriş denemesi/) as HTMLInputElement;
    await user.clear(attempts);
    await user.click(screen.getByRole('button', { name: 'Ayarları kaydet' }));

    expect(await screen.findByText('Maksimum giriş denemesi zorunludur')).toBeTruthy();
    expect(putCalls()).toHaveLength(0);
  });

  test('aralık dışı giriş denemesi (11) reddedilir', async () => {
    mockApi();
    const user = userEvent.setup();
    await renderReadyPage('tr');

    const attempts = screen.getByLabelText(/Maksimum giriş denemesi/) as HTMLInputElement;
    await user.clear(attempts);
    await user.type(attempts, '11');
    await user.click(screen.getByRole('button', { name: 'Ayarları kaydet' }));

    expect(
      await screen.findByText('Maksimum giriş denemesi 1-10 arasında bir tam sayı olmalıdır')
    ).toBeTruthy();
    expect(putCalls()).toHaveLength(0);
  });

  test('biçimsiz destek telefonu reddedilir, boş bırakılabilir', async () => {
    mockApi();
    const user = userEvent.setup();
    await renderReadyPage('tr');

    const phone = screen.getByLabelText(/Destek telefonu/) as HTMLInputElement;
    await user.clear(phone);
    await user.type(phone, 'telefon yok');
    await user.click(screen.getByRole('button', { name: 'Ayarları kaydet' }));

    expect(await screen.findByText(/Geçerli bir telefon numarası giriniz/)).toBeTruthy();
    expect(putCalls()).toHaveLength(0);

    // Boş telefon geçerlidir (varsayılan ayar '').
    await user.clear(phone);
    await user.click(screen.getByRole('button', { name: 'Ayarları kaydet' }));
    await waitFor(() => expect(putCalls()).toHaveLength(1));
    expect(lastPutBody().supportPhone).toBe('');
  });

  test('geçerli değerler (1-10 sınırı dahil) sayı olarak kaydedilir', async () => {
    mockApi();
    const user = userEvent.setup();
    await renderReadyPage('tr');

    const attempts = screen.getByLabelText(/Maksimum giriş denemesi/) as HTMLInputElement;
    await user.clear(attempts);
    await user.type(attempts, '10');
    await user.click(screen.getByRole('button', { name: 'Ayarları kaydet' }));

    await waitFor(() => expect(putCalls()).toHaveLength(1));
    const body = lastPutBody();
    expect(body.maxLoginAttempts).toBe(10);
    expect(typeof body.maxLoginAttempts).toBe('number');
    expect(screen.queryByRole('alert')).toBeNull();
  });

  test('alanı düzeltmek o alanın hatasını temizler', async () => {
    mockApi();
    const user = userEvent.setup();
    await renderReadyPage('tr');

    const name = screen.getByLabelText(/Platform adı/) as HTMLInputElement;
    await user.clear(name);
    await user.click(screen.getByRole('button', { name: 'Ayarları kaydet' }));
    expect(await screen.findByText('Platform adı zorunludur')).toBeTruthy();

    await user.type(name, 'Yeni Platform');
    await waitFor(() => expect(screen.queryByText('Platform adı zorunludur')).toBeNull());
    expect(name.getAttribute('aria-invalid')).toBeNull();
  });
});
