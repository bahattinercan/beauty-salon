/**
 * #24 — `src/lib/api.ts` oturum yenileme sözleşmesi.
 *
 * Kapsam: (a) `ApiError` HTTP durumunu ve gövdeyi taşır, (b) 401'de TEK yenileme
 * yapılır ve istek BİR kez tekrarlanır, (c) eşzamanlı 401'ler tek yenileme
 * isteğini paylaşır (single-flight), (d) yenileme başarısızsa oturum temizlenir +
 * `/login`e yönlendirilir ve sonsuz döngü oluşmaz, (e) refresh token yokken
 * boşuna `/auth/refresh` çağrılmaz.
 *
 * Ağ yok: `globalThis.fetch` sahte yanıtlarla değiştirilir; `localStorage` ve
 * `window.location` `tests/helpers/dom.mjs` ile kurulur.
 */
import { test, mock } from 'node:test';
import assert from 'node:assert/strict';

import { installDom } from '../helpers/dom.mjs';

type ApiModule = typeof import('../../src/lib/api.ts');

const apiModule: Promise<ApiModule> = import('../../src/lib/api.ts');

/**
 * Ayrı dosya bilinçli: `api.ts` tek uçuşlu yenileme için modül düzeyinde state
 * tutuyor; her test dosyası taze modül örneği alır.
 */
interface FakeResponse {
  ok: boolean;
  status: number;
  json: () => Promise<unknown>;
}

const jsonResponse = (status: number, body: unknown): FakeResponse => ({
  ok: status >= 200 && status < 300,
  status,
  json: async () => body,
});

function mockFetch(handler: (url: string, init: RequestInit) => FakeResponse) {
  const calls: Array<{ url: string; init: RequestInit }> = [];
  const fn = mock.method(globalThis, 'fetch', async (url: string, init: RequestInit) => {
    calls.push({ url: String(url), init });
    return handler(String(url), init);
  });
  return { calls, restore: () => fn.mock.restore() };
}

const isRefresh = (url: string) => url.endsWith('/auth/refresh');
const headersOf = (init: RequestInit) => init.headers as Record<string, string>;

/** `/login` yönlendirmesini yakalayan sahte `window.location`. */
function installRedirectSpy() {
  const targets: string[] = [];
  (globalThis as { location?: { replace: (url: string) => void } }).location = {
    replace: (url: string) => targets.push(url),
  };
  return {
    targets,
    restore() {
      delete (globalThis as { location?: unknown }).location;
    },
  };
}

test('ApiError: HTTP durumunu ve ayrıştırılmış gövdeyi taşır, mesaj metni korunur', async () => {
  const { apiFetch, ApiError, isUnauthorized } = await apiModule;
  const fetchSpy = mockFetch(() => jsonResponse(403, { message: 'Yetkiniz yok' }));
  try {
    await assert.rejects(
      () => apiFetch('/admin/dashboard'),
      (error: unknown) => {
        assert.equal(error instanceof ApiError, true);
        const apiError = error as InstanceType<typeof ApiError>;
        assert.equal(apiError.status, 403);
        assert.equal(apiError.message, 'Yetkiniz yok');
        assert.deepEqual(apiError.payload, { message: 'Yetkiniz yok' });
        assert.equal(isUnauthorized(apiError), false, '403 yetkisizlik değil');
        return true;
      }
    );
  } finally {
    fetchSpy.restore();
  }
});

test('401: tek yenileme yapılır, istek yeni token ile BİR kez tekrarlanır', async () => {
  const { apiFetch } = await apiModule;
  const dom = installDom({ storage: { access_token: 'eski-token', refresh_token: 'refresh-1' } });
  const redirects = installRedirectSpy();
  let salonCalls = 0;
  const fetchSpy = mockFetch((url) => {
    if (isRefresh(url)) {
      return jsonResponse(200, { data: { accessToken: 'yeni-token', refreshToken: 'refresh-2' } });
    }
    salonCalls += 1;
    return salonCalls === 1
      ? jsonResponse(401, { message: 'Oturum süresi dolmuş, lütfen tekrar giriş yapın' })
      : jsonResponse(200, { items: [] });
  });

  try {
    const body = (await apiFetch('/salons')) as { items: unknown[] };
    assert.deepEqual(body, { items: [] });

    const refreshCalls = fetchSpy.calls.filter((call) => isRefresh(call.url));
    assert.equal(refreshCalls.length, 1, 'tam olarak bir yenileme');
    assert.equal(
      JSON.parse(String(refreshCalls[0].init.body)).refreshToken,
      'refresh-1',
      'yenileme eldeki refresh token ile yapılır'
    );

    assert.equal(salonCalls, 2, 'ilk istek + tek tekrar');
    assert.equal(
      headersOf(fetchSpy.calls[fetchSpy.calls.length - 1].init).Authorization,
      'Bearer yeni-token',
      'tekrar YENİ access token ile gider'
    );

    assert.equal(dom.store.get('access_token'), 'yeni-token', 'yeni access token yazıldı');
    assert.equal(dom.store.get('refresh_token'), 'refresh-2', 'dönen refresh token yazıldı');
    assert.deepEqual(redirects.targets, [], 'oturum düşmedi: yönlendirme yok');
  } finally {
    fetchSpy.restore();
    redirects.restore();
    dom.restore();
  }
});

test('eşzamanlı 401\'ler TEK yenileme isteğini paylaşır (single-flight)', async () => {
  const { apiFetch } = await apiModule;
  const dom = installDom({ storage: { access_token: 'eski-token', refresh_token: 'refresh-1' } });
  const redirects = installRedirectSpy();
  const seen = new Map<string, number>();
  const fetchSpy = mockFetch((url, init) => {
    if (isRefresh(url)) {
      return jsonResponse(200, { data: { accessToken: 'yeni-token' } });
    }
    const path = new URL(url).pathname.replace('/api/v1', '');
    const count = (seen.get(path) ?? 0) + 1;
    seen.set(path, count);
    const authorized = headersOf(init).Authorization === 'Bearer yeni-token';
    return count === 1 && !authorized
      ? jsonResponse(401, { message: 'Oturum süresi dolmuş' })
      : jsonResponse(200, { path });
  });

  try {
    const [salons, users] = await Promise.all([
      apiFetch<{ path: string }>('/salons'),
      apiFetch<{ path: string }>('/users'),
    ]);

    assert.equal(salons.path, '/salons');
    assert.equal(users.path, '/users');
    assert.equal(
      fetchSpy.calls.filter((call) => isRefresh(call.url)).length,
      1,
      'iki 401 => tek yenileme'
    );
    assert.deepEqual(redirects.targets, []);
  } finally {
    fetchSpy.restore();
    redirects.restore();
    dom.restore();
  }
});

test('yenileme başarısızsa oturum temizlenir, /login\'e gidilir, döngü oluşmaz', async () => {
  const { apiFetch, isUnauthorized } = await apiModule;
  const dom = installDom({
    storage: {
      access_token: 'eski-token',
      refresh_token: 'gecersiz-refresh',
      user: JSON.stringify({ role: 'ADMIN' }),
    },
  });
  const redirects = installRedirectSpy();
  let protectedCalls = 0;
  const fetchSpy = mockFetch((url) => {
    if (isRefresh(url)) return jsonResponse(401, { message: 'Geçersiz refresh token' });
    protectedCalls += 1;
    return jsonResponse(401, { message: 'Oturum süresi dolmuş, lütfen tekrar giriş yapın' });
  });

  try {
    await assert.rejects(
      () => apiFetch('/admin/dashboard'),
      (error: unknown) => {
        assert.equal(isUnauthorized(error), true, 'hata 401 olarak işaretlenir');
        assert.equal(
          (error as Error).message,
          'Oturum süresi dolmuş, lütfen tekrar giriş yapın',
          'mesaj metni API\'den geldiği gibi kalır'
        );
        return true;
      }
    );

    assert.equal(protectedCalls, 1, 'yenileme başarısızken istek tekrarlanmaz');
    assert.equal(fetchSpy.calls.length, 2, 'ilk istek + tek yenileme denemesi');
    assert.equal(dom.store.has('access_token'), false);
    assert.equal(dom.store.has('refresh_token'), false);
    assert.equal(dom.store.has('user'), false);
    assert.deepEqual(redirects.targets, ['/login']);
  } finally {
    fetchSpy.restore();
    redirects.restore();
    dom.restore();
  }
});

test('refresh token yokken /auth/refresh çağrılmaz, oturum yine kapatılır', async () => {
  const { apiFetch } = await apiModule;
  const dom = installDom({ storage: { access_token: 'eski-token' } });
  const redirects = installRedirectSpy();
  const fetchSpy = mockFetch(() => jsonResponse(401, { message: 'Erişim için giriş yapmanız gerekiyor' }));

  try {
    await assert.rejects(() => apiFetch('/salons'));
    assert.equal(fetchSpy.calls.filter((call) => isRefresh(call.url)).length, 0);
    assert.equal(fetchSpy.calls.length, 1, 'tek istek: yenileme denenmedi');
    assert.equal(dom.store.has('access_token'), false);
    assert.deepEqual(redirects.targets, ['/login']);
  } finally {
    fetchSpy.restore();
    redirects.restore();
    dom.restore();
  }
});
