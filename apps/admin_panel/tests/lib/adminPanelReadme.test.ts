/**
 * #45 — `docs/admin-panel/README.md` sürüklenme kapısı.
 *
 * Neden: README bir zamanlar var olmayan sayfaları (`favorites/page.tsx`),
 * var olmayan bir bileşeni (`Sidebar.tsx`) ve var olmayan rotaları (`/register`,
 * `/dashboard`) anlatıyordu; kimse fark etmedi çünkü hiçbir kapı denetlemiyordu.
 *
 * Bu test üç şeyi kilitler:
 *  (a) README'de backtick içinde geçen her `src/...` yolu diskte var,
 *  (b) Routing bloklarındaki her rota `src/app` altında bir sayfaya çözülüyor
 *      ve tersi: her gerçek rota README'de yazılı,
 *  (c) eski/yanlış adlar (`Sidebar`, `SalonMainScaffold`, `favorites/page.tsx`)
 *      geri dönmüyor.
 */
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { existsSync, readFileSync, readdirSync, statSync } from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const appDir = path.resolve(here, '../..');
const repoRoot = path.resolve(appDir, '../..');
const readmePath = path.join(repoRoot, 'docs', 'admin-panel', 'README.md');
const readme = readFileSync(readmePath, 'utf8');

const ADMIN_PREFIX = 'apps/admin_panel/';

/** `src/components/{shell,ui}.tsx` gibi kısa yazımları gerçek yollara açar. */
function expandBraces(value: string): string[] {
  const match = value.match(/\{([^}]*)\}/);
  if (!match) return [value];
  return match[1]
    .split(',')
    .flatMap((part) => expandBraces(value.replace(match[0], part)));
}

/** README'de backtick içinde geçen admin_panel yolları (`src/...`). */
function documentedPaths(): string[] {
  const found = new Set<string>();
  for (const match of readme.matchAll(/`([^`\n]+)`/g)) {
    let value = match[1].trim();
    if (value.startsWith(ADMIN_PREFIX)) value = value.slice(ADMIN_PREFIX.length);
    if (!value.startsWith('src/')) continue;
    if (/[\s<>|]/.test(value)) continue;
    found.add(value.replace(/[.,;:]+$/, ''));
  }
  return [...found];
}

/** Yıldızlı yol (`messages/*`) için üst dizin + sonek eşleşmesi denetlenir. */
function wildcardExists(docPath: string): boolean {
  const starIndex = docPath.indexOf('*');
  const dir = path.join(appDir, path.dirname(docPath.slice(0, starIndex) + 'x'));
  if (!existsSync(dir) || !statSync(dir).isDirectory()) return false;
  const suffix = docPath.slice(starIndex + 1);
  return readdirSync(dir).some((entry) => entry.endsWith(suffix));
}

/** Routing kod bloklarındaki rota satırları: `/salons   → ...`. */
function documentedRoutes(): string[] {
  const routes = new Set<string>();
  for (const match of readme.matchAll(/^\s*(\/[a-z-]*)\s{2,}/gm)) routes.add(match[1]);
  return [...routes];
}

/** Rota → `src/app` altındaki sayfa dosyası. */
function pageFileFor(route: string): string {
  return route === '/'
    ? path.join(appDir, 'src', 'app', 'page.tsx')
    : path.join(appDir, 'src', 'app', ...route.slice(1).split('/'), 'page.tsx');
}

/** `src/app` altındaki gerçek rota dizinleri. */
function realRouteDirs(): string[] {
  const appRoot = path.join(appDir, 'src', 'app');
  return readdirSync(appRoot, { withFileTypes: true })
    .filter((entry) => entry.isDirectory() && !entry.name.startsWith('_'))
    .filter((entry) => existsSync(path.join(appRoot, entry.name, 'page.tsx')))
    .map((entry) => entry.name)
    .sort();
}

test('README`deki her src/ yolu diskte var (#45)', () => {
  const paths = documentedPaths();
  assert.ok(paths.length >= 15, `beklenen path sayısı düşük: ${paths.length}`);

  const missing = paths
    .flatMap(expandBraces)
    .filter((docPath) => (docPath.includes('*') ? !wildcardExists(docPath) : !existsSync(path.join(appDir, docPath))));

  assert.deepEqual(missing, [], `README var olmayan yolları anlatıyor: ${missing.join(', ')}`);
});

test('Routing`deki her rota src/app altında bir sayfaya çözülür (#45)', () => {
  const routes = documentedRoutes();
  assert.ok(routes.includes('/'), 'dashboard rotası (/) yazılı olmalı');
  assert.ok(routes.includes('/login'), '/login rotası yazılı olmalı');

  const broken = routes.filter((route) => !existsSync(pageFileFor(route)));
  assert.deepEqual(broken, [], `README rotası sayfa bulamadı: ${broken.join(', ')}`);
});

test('her gerçek rota README`de yazılı (#45)', () => {
  const documented = documentedRoutes();
  const missing = realRouteDirs().filter((dir) => !documented.includes(`/${dir}`));

  assert.deepEqual(missing, [], `README icinde gecmeyen rota(lar): ${missing.join(', ')}`);
  // login/salons/reviews artık listede: eski README bunları atlıyordu.
  for (const required of ['login', 'salons', 'reviews', 'settings']) {
    assert.ok(documented.includes(`/${required}`), `/${required} eksik`);
  }
});

test('üç provider ve shell bileşenleri README`de geçer (#45)', () => {
  for (const provider of ['DashboardProvider', 'LocaleProvider', 'ThemeProvider']) {
    assert.ok(readme.includes(provider), `${provider} README icinde yok`);
  }
  for (const shell of ['AppShell', 'SideRail', 'MobileDrawer', 'BottomPillNav', 'PageHeader']) {
    assert.ok(readme.includes(shell), `${shell} README icinde yok`);
  }
});

test('dashboard "/" olarak anlatılır; eski adlar geri dönmez (#45)', () => {
  for (const legacy of ['Sidebar', 'SalonMainScaffold', 'favorites/page.tsx']) {
    assert.equal(readme.includes(legacy), false, `eski ad README icinde kaldi: ${legacy}`);
  }

  // `/dashboard` yalnız iki yerde geçebilir: "böyle bir rota yok" cümleleri ve
  // `/admin/dashboard` API ucu. Rota olarak listelenmemeli.
  const routeMentions = documentedRoutes();
  assert.equal(routeMentions.includes('/dashboard'), false, '/dashboard rota olarak listelenmiş');

  // İki dilde de "dashboard /" cümlesi bulunur (TR + EN bölümleri).
  assert.ok(readme.includes('Dashboard **`/`** adresindedir'), 'TR bölümünde dashboard notu yok');
  assert.ok(readme.includes('The dashboard is **`/`**'), 'EN bölümünde dashboard notu yok');
  // Dosya iki dilli: hem Türkçe hem İngilizce yapı bölümü var.
  assert.ok(readme.includes('## Proje Yapısı'), 'TR yapı bölümü yok');
  assert.ok(readme.includes('## Project structure and routing (English)'), 'EN yapı bölümü yok');
});
