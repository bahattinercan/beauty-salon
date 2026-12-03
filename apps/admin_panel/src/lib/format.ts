/**
 * Tarih ve para biçimlendirmesi — panelin **tek** biçimlendirme noktası (#10).
 *
 * Neden tek dosya: tarih/para her ekranda ayrı ayrı `Intl` çağırıyordu ve her
 * kopyanın `locale = 'tr'` varsayılanı vardı. Çağıran `locale` geçirmeyi unuttuğu
 * anda İngilizce arayüzde Türkçe biçim basılıyordu. Burada varsayılan **yoktur**:
 * `locale` zorunlu parametredir, dil `useI18n()` üzerinden gelir.
 *
 * Sözleşme:
 *  - Dolu/geçerli değer → etkin dilde biçimlenir (`30 Eylül 2026` / `September 30, 2026`,
 *    `₺1.500` / `TRY 1,500`).
 *  - Boş (`null`/`undefined`/`''`) veya sayıya çevrilemeyen tutar → `EMPTY_VALUE` (`—`).
 *    `NaN`, `Invalid Date` ya da uydurma `0` basılmaz.
 *  - Ayrıştırılamayan **dolu** tarih metni ham hâliyle basılır: kullanıcıya
 *    "Invalid Date" yerine API'den gelen değeri gösterir (mevcut davranış korunur).
 *  - `YYYY-MM-DD` (DATEONLY) **yerel** güne çevrilir; `new Date('2026-09-30')` UTC
 *    gece yarısı okur ve negatif saat dilimlerinde günü bir geri kaydırırdı.
 *
 * Biçimleyiciler `locale` başına önbelleklenir: tablo satırı başına `Intl` kurmak
 * gereksiz maliyettir, önbellek çıktıyı değiştirmez. Bağımlılık eklenmedi — `Intl`
 * platformda var (Node 22 + tüm hedef tarayıcılar).
 */
import type { Locale } from './i18n/index.ts';

/** Boş/eksik değer yer tutucusu — iki dilde de aynı tipografik işaret. */
export const EMPTY_VALUE = '—';

/** Panelin para birimi tek yerde: API sözleşmesi de TRY döner. */
export const CURRENCY = 'TRY';

/** Biçimlendirilebilir tarih girdisi: ISO metni, DATEONLY, epoch ms veya `Date`. */
export type DateInput = string | number | Date | null | undefined;
/** Biçimlendirilebilir tutar girdisi: API `number` döner, savunma için metin de kabul. */
export type MoneyInput = number | string | null | undefined;

/** Uzun tarih: `30 Eylül 2026` / `September 30, 2026` (kullanıcı, yorum, dashboard). */
const LONG_DATE: Intl.DateTimeFormatOptions = { year: 'numeric', month: 'long', day: 'numeric' };
/** Kısa tarih: `30 Eyl 2026` / `Sep 30, 2026` (randevu tablosu gibi yoğun yerler). */
const SHORT_DATE: Intl.DateTimeFormatOptions = { day: '2-digit', month: 'short', year: 'numeric' };
/** Para: tam lira (`maximumFractionDigits: 0`) — panelde kuruş gösterilmez. */
const MONEY: Intl.NumberFormatOptions = {
  style: 'currency',
  currency: CURRENCY,
  maximumFractionDigits: 0,
};

const DATE_ONLY = /^(\d{4})-(\d{2})-(\d{2})$/;

type DatePreset = 'long' | 'short';

const dateFormats = new Map<string, Intl.DateTimeFormat>();
const moneyFormats = new Map<string, Intl.NumberFormat>();

function dateFormat(locale: Locale, preset: DatePreset): Intl.DateTimeFormat {
  const key = `${locale}:${preset}`;
  let formatter = dateFormats.get(key);
  if (!formatter) {
    formatter = new Intl.DateTimeFormat(locale, preset === 'long' ? LONG_DATE : SHORT_DATE);
    dateFormats.set(key, formatter);
  }
  return formatter;
}

function moneyFormat(locale: Locale): Intl.NumberFormat {
  let formatter = moneyFormats.get(locale);
  if (!formatter) {
    formatter = new Intl.NumberFormat(locale, MONEY);
    moneyFormats.set(locale, formatter);
  }
  return formatter;
}

/** Girdiyi `Date`e indirger; boş/ayrıştırılamayan değer `null` (çağıran karar verir). */
function toDate(value: DateInput): Date | null {
  if (value === null || value === undefined) return null;
  if (value instanceof Date) return Number.isNaN(value.getTime()) ? null : value;
  if (typeof value === 'number') {
    const fromEpoch = new Date(value);
    return Number.isNaN(fromEpoch.getTime()) ? null : fromEpoch;
  }
  const raw = value.trim();
  if (raw === '') return null;
  const dateOnly = DATE_ONLY.exec(raw);
  const parsed = dateOnly
    ? new Date(Number(dateOnly[1]), Number(dateOnly[2]) - 1, Number(dateOnly[3]))
    : new Date(raw);
  return Number.isNaN(parsed.getTime()) ? null : parsed;
}

/** Ayrıştırılamayan değer: dolu metin ham basılır, boş/eksik `EMPTY_VALUE` olur. */
function unformattable(value: DateInput): string {
  return typeof value === 'string' && value.trim() !== '' ? value : EMPTY_VALUE;
}

/** Tutarı sonlu sayıya indirger; boş/`NaN`/sonsuz değer `null`. */
function toAmount(value: MoneyInput): number | null {
  if (value === null || value === undefined) return null;
  if (typeof value === 'string' && value.trim() === '') return null;
  const amount = typeof value === 'number' ? value : Number(value.trim());
  return Number.isFinite(amount) ? amount : null;
}

/** Uzun tarih (gün + ay adı + yıl) — etkin dile göre. */
export function formatDate(value: DateInput, locale: Locale): string {
  const date = toDate(value);
  return date === null ? unformattable(value) : dateFormat(locale, 'long').format(date);
}

/** Kısa tarih (iki haneli gün + kısa ay + yıl) — etkin dile göre. */
export function formatShortDate(value: DateInput, locale: Locale): string {
  const date = toDate(value);
  return date === null ? unformattable(value) : dateFormat(locale, 'short').format(date);
}

/** Para: `₺1.500` (tr) / `TRY 1,500` (en) — tam lira, etkin dile göre. */
export function formatMoney(value: MoneyInput, locale: Locale): string {
  const amount = toAmount(value);
  return amount === null ? EMPTY_VALUE : moneyFormat(locale).format(amount);
}
