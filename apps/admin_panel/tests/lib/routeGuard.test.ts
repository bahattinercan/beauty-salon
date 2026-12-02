/**
 * #26 — `src/lib/routeGuard.ts`: sunucu tarafı yönlendirme kararı (SAF).
 *
 * Kapsam: oturum çerezi yokken korumalı yollar `/login`e gider, `/login` her
 * zaman açıktır, ADMIN dışındaki çerez değeri içeri almaz, alt yollar da korunur.
 * Ayrıca çerez/oturum temizliği ve `redirectToLogin` davranışı.
 *
 * Neden kapı: bu karar yanlışsa panel ya oturumsuz açılır (3 ekran) ya da
 * giriş ekranı kilitlenir.
 */
import { test } from 'node:test';
import assert from 'node:assert/strict';

import { installDom } from '../helpers/dom.mjs';

type GuardModule = typeof import('../../src/lib/routeGuard.ts');

const guardModule: Promise<GuardModule> = import('../../src/lib/routeGuard.ts');

const { decideRouteGuard } = await guardModule;

test('oturum çerezi yokken korumalı yollar /login`e yönlendirilir', () => {
  for (const pathname of ['/', '/users', '/settings', '/appointments', '/categories', '/reviews', '/salons']) {
    assert.deepEqual(
      decideRouteGuard({ pathname, sessionRole: null }),
      { type: 'redirect', to: '/login' },
      `${pathname} korumasız kalmamalı`
    );
  }
});

test('/login her zaman açıktır (yönlendirme döngüsü yok)', () => {
  assert.deepEqual(decideRouteGuard({ pathname: '/login', sessionRole: null }), { type: 'allow' });
});

test('ADMIN rolü taşıyan çerez korumalı yolu açar', () => {
  assert.deepEqual(
    decideRouteGuard({ pathname: '/users', sessionRole: 'ADMIN' }),
    { type: 'allow' }
  );
});

test('ADMIN dışındaki rol çerezle içeri giremez', () => {
  for (const role of ['USER', 'SALON_OWNER', '', 'admin']) {
    assert.deepEqual(
      decideRouteGuard({ pathname: '/users', sessionRole: role }),
      { type: 'redirect', to: '/login' },
      `${role || '(boş)'} rolü admin sayılmamalı`
    );
  }
});

test('alt yollar da korunur (yeni sayfa guard`a takılmadan eklenemez)', () => {
  assert.deepEqual(
    decideRouteGuard({ pathname: '/appointments/42', sessionRole: null }),
    { type: 'redirect', to: '/login' }
  );
});

test('setSessionCookie/clearSessionCookie: çerez yazılır ve silinir', async () => {
  const { setSessionCookie, clearSessionCookie, ADMIN_SESSION_COOKIE } = await guardModule;
  const dom = installDom();
  const cookies: string[] = [];
  Object.defineProperty(globalThis, 'document', {
    configurable: true,
    value: {
      set cookie(value: string) {
        cookies.push(value);
      },
    },
  });

  try {
    setSessionCookie('ADMIN');
    assert.match(cookies[0], new RegExp(`^${ADMIN_SESSION_COOKIE}=ADMIN`));
    assert.match(cookies[0], /Path=\//);

    clearSessionCookie();
    assert.match(cookies[1], new RegExp(`^${ADMIN_SESSION_COOKIE}=;`));
    assert.match(cookies[1], /Max-Age=0/);
  } finally {
    delete (globalThis as { document?: unknown }).document;
    dom.restore();
  }
});

test('clearStoredSession: token`ları ve oturum çerezini birlikte temizler', async () => {
  const { clearStoredSession, ADMIN_SESSION_COOKIE } = await guardModule;
  const dom = installDom({
    storage: { access_token: 'a', refresh_token: 'r', user: '{}', diger: 'dokunma' },
  });
  const cookies: string[] = [];
  Object.defineProperty(globalThis, 'document', {
    configurable: true,
    value: {
      set cookie(value: string) {
        cookies.push(value);
      },
    },
  });

  try {
    clearStoredSession();
    assert.deepEqual(dom.removed.sort(), ['access_token', 'refresh_token', 'user']);
    assert.equal(dom.store.get('diger'), 'dokunma');
    assert.equal(cookies.length, 1);
    assert.match(cookies[0], new RegExp(`^${ADMIN_SESSION_COOKIE}=;`));
  } finally {
    delete (globalThis as { document?: unknown }).document;
    dom.restore();
  }
});

test('redirectToLogin: window.location.replace("/login") çağırır', async () => {
  const { redirectToLogin } = await guardModule;
  const dom = installDom();
  const targets: string[] = [];
  (globalThis as { location?: unknown }).location = {
    replace: (url: string) => targets.push(url),
  };

  try {
    redirectToLogin();
    assert.deepEqual(targets, ['/login']);
  } finally {
    delete (globalThis as { location?: unknown }).location;
    dom.restore();
  }
});

test('redirectToLogin: window yokken (SSR) sessizce döner', async () => {
  const { redirectToLogin } = await guardModule;
  assert.equal(typeof globalThis.window, 'undefined');
  redirectToLogin();
});
