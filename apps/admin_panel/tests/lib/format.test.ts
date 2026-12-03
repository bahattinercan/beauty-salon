/**
 * #10 — `src/lib/format.ts`: tarih ve para biçimi **etkin locale'e** bağlıdır.
 *
 * Kapsam:
 *  - (a) aynı girdi tr ve en için FARKLI tarih/para üretir (sabit `tr-TR` yok),
 *  - (b) boş/eksik/bozuk değer güvenli basılır: `NaN` ve `Invalid Date` yok —
 *        eksik değer `EMPTY_VALUE`, ayrıştırılamayan dolu metin ham hâliyle,
 *  - (c) DATEONLY (`YYYY-MM-DD`) değerler **yerel** güne çevrilir (UTC kayması yok),
 *  - (d) regresyon kapısı: `src` altında `format.ts` dışında `Intl.DateTimeFormat` /
 *        `Intl.NumberFormat` / `toLocale*String` çağrısı ve `locale: Locale = 'tr'`
 *        varsayılanı kalmaz — biçimlendirme tek noktadan gelir.
 *
 * Bağımlılık yok: modül saf TS (`Intl` platformda var), `node --test` ile koşar.
 */
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readdirSync, readFileSync } from 'node:fs';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';

import { EMPTY_VALUE, formatDate, formatMoney, formatShortDate } from '../../src/lib/format.ts';

const SRC_DIR = fileURLToPath(new URL('../../src', import.meta.url));
const FORMAT_MODULE = join(SRC_DIR, 'lib', 'format.ts');

/** `src` altındaki tüm `.ts`/`.tsx` dosyaları (mutlak yol). */
function sourceFiles(dir: string = SRC_DIR): string[] {
  const out: string[] = [];
  for (const entry of readdirSync(dir, { withFileTypes: true })) {
    const full = join(dir, entry.name);
    if (entry.isDirectory()) {
      out.push(...sourceFiles(full));
    } else if (entry.name.endsWith('.ts') || entry.name.endsWith('.tsx')) {
      out.push(full);
    }
  }
  return out;
}

test('formatDate: aynı girdi tr ve en için farklı uzun tarih üretir', () => {
  const tr = formatDate('2026-09-30', 'tr');
  const en = formatDate('2026-09-30', 'en');

  assert.equal(tr, '30 Eylül 2026');
  assert.equal(en, 'September 30, 2026');
  assert.notEqual(tr, en);
});

test('formatShortDate: aynı girdi tr ve en için farklı kısa tarih üretir', () => {
  const tr = formatShortDate('2026-09-30', 'tr');
  const en = formatShortDate('2026-09-30', 'en');

  assert.equal(tr, '30 Eyl 2026');
  assert.equal(en, 'Sep 30, 2026');
  assert.notEqual(tr, en);
});

test('formatShortDate: DATEONLY değeri yerel güne çevrilir (UTC bir gün kaydırmaz)', () => {
  // `new Date('2026-09-30')` UTC gece yarısı okur ve negatif saat dilimlerinde
  // 29 Eylül basardı; modül günü yerel takvimden kurar.
  const tr = formatShortDate('2026-09-30', 'tr');

  assert.equal(tr, '30 Eyl 2026');
  assert.ok(!tr.includes('29'), `gün kayması olmamalı, gelen: ${tr}`);
});

test('formatMoney: aynı tutar tr ve en için farklı para biçimi üretir', () => {
  const tr = formatMoney(1500.5, 'tr');
  const en = formatMoney(1500.5, 'en');

  assert.equal(
    tr,
    new Intl.NumberFormat('tr', {
      style: 'currency',
      currency: 'TRY',
      maximumFractionDigits: 0,
    }).format(1500.5)
  );
  assert.equal(
    en,
    new Intl.NumberFormat('en', {
      style: 'currency',
      currency: 'TRY',
      maximumFractionDigits: 0,
    }).format(1500.5)
  );
  assert.notEqual(tr, en);
  // Simge tarafı da dilsiz değil: tr `₺`, en `TRY`. İlk boyamada simge değişmez.
  assert.ok(tr.includes('₺'), `tr tutarında ₺ beklenir, gelen: ${tr}`);
  assert.ok(en.includes('TRY'), `en tutarında TRY beklenir, gelen: ${en}`);
  assert.ok(!en.includes('₺'), `en tutarında ₺ olmamalı, gelen: ${en}`);
});

test('formatMoney: tam lira (kuruş basılmaz) ve sayısal metin kabul edilir', () => {
  assert.equal(formatMoney(12500, 'tr'), new Intl.NumberFormat('tr', {
    style: 'currency',
    currency: 'TRY',
    maximumFractionDigits: 0,
  }).format(12500));
  assert.equal(formatMoney('750', 'en'), new Intl.NumberFormat('en', {
    style: 'currency',
    currency: 'TRY',
    maximumFractionDigits: 0,
  }).format(750));
});

test('boş/eksik değerler EMPTY_VALUE basar (NaN / Invalid Date yok)', () => {
  for (const locale of ['tr', 'en'] as const) {
    for (const value of [null, undefined, '', '   ']) {
      assert.equal(formatDate(value, locale), EMPTY_VALUE, `formatDate(${String(value)})`);
      assert.equal(formatShortDate(value, locale), EMPTY_VALUE, `formatShortDate(${String(value)})`);
      assert.equal(formatMoney(value, locale), EMPTY_VALUE, `formatMoney(${String(value)})`);
    }
    // Bozuk `Date` nesnesi ve sonsuz tutar da eksik sayılır.
    assert.equal(formatDate(new Date(Number.NaN), locale), EMPTY_VALUE);
    assert.equal(formatMoney(Number.NaN, locale), EMPTY_VALUE);
    assert.equal(formatMoney(Number.POSITIVE_INFINITY, locale), EMPTY_VALUE);
  }
});

test('ayrıştırılamayan DOLU tarih metni ham hâliyle basılır', () => {
  // Kullanıcıya "Invalid Date" göstermek yerine API'den gelen değer korunur.
  assert.equal(formatDate('belirsiz', 'tr'), 'belirsiz');
  assert.equal(formatShortDate('belirsiz', 'en'), 'belirsiz');
});

test('biçimlendirme yalnız src/lib/format.ts içinde kurulur (sabit locale kopyası yok)', () => {
  const inline = /new Intl\.(DateTimeFormat|NumberFormat)|toLocale(?:Date|Time)?String\(/;
  const offenders = sourceFiles()
    .filter((file) => file !== FORMAT_MODULE)
    .filter((file) => inline.test(readFileSync(file, 'utf8')))
    .map((file) => file.slice(SRC_DIR.length + 1));

  assert.deepEqual(offenders, [], `yerel Intl kopyası kalmamalı: ${offenders.join(', ')}`);
});

test('src altında biçimlendirme için sabit tr varsayılanı yok', () => {
  const offenders = sourceFiles()
    .filter((file) => /locale(?:Mode)?\s*:\s*Locale\s*=\s*['"]tr['"]/.test(readFileSync(file, 'utf8')))
    .map((file) => file.slice(SRC_DIR.length + 1));

  assert.deepEqual(offenders, [], `varsayılan locale literali kalmamalı: ${offenders.join(', ')}`);
});
