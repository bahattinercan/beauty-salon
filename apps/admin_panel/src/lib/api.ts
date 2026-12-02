// Uzantı bilinçli (`.ts`): bu modül `node --test` altında da yükleniyor ve Node
// ESM uzantısız göreli yolu çözmez (tsconfig `allowImportingTsExtensions`).
import { clearStoredSession, redirectToLogin } from './routeGuard.ts';

const API_BASE = process.env.NEXT_PUBLIC_API_URL || 'http://localhost:3000/api/v1';

/**
 * API hatası — HTTP durum kodunu ve ayrıştırılmış gövdeyi taşır (#24).
 *
 * Neden gerekliydi: eskiden yalnız `Error(message)` fırlatılıyordu ve dört liste
 * sayfası 401'i `message.includes('401')` ile arıyordu. API'nin 401 gövdesi
 * "Oturum süresi dolmuş, lütfen tekrar giriş yapın" gibi bir CÜMLE olduğu için
 * o arama hiç eşleşmiyor, oturum düşünce sayfa ölü hata ekranında kalıyordu.
 *
 * Mesaj metni DEĞİŞMEDİ: kullanıcıya gösterilen metin hâlâ API'nin `message`
 * alanı (yoksa `API error <status>`).
 */
export class ApiError extends Error {
  readonly status: number;
  readonly payload: unknown;

  constructor(status: number, message: string, payload: unknown = null) {
    super(message);
    this.status = status;
    this.payload = payload;
  }
}

/** Yetkisiz (401) hatası mı? Sayfalar metin aramak yerine bunu kullanır. */
export function isUnauthorized(error: unknown): boolean {
  return error instanceof ApiError && error.status === 401;
}

/** Hata mesajı: API'nin `message` alanı, yoksa `API error <status>` yedeği. */
function errorMessage(payload: unknown, status: number): string {
  const message = (payload as { message?: unknown } | null | undefined)?.message;
  if (typeof message === 'string' && message.length > 0) return message;
  return `API error ${status}`;
}

async function readPayload(res: Response): Promise<unknown> {
  try {
    return await res.json();
  } catch {
    return null;
  }
}

function storedAccessToken(): string | null {
  return typeof window === 'undefined' ? null : localStorage.getItem('access_token');
}

function buildInit(options: RequestInit | undefined, token: string | null): RequestInit {
  return {
    ...options,
    headers: {
      'Content-Type': 'application/json',
      ...(token ? { Authorization: `Bearer ${token}` } : {}),
      ...options?.headers,
    },
  };
}

interface Attempt {
  res: Response;
  payload: unknown;
}

async function attempt(path: string, options: RequestInit | undefined, token: string | null): Promise<Attempt> {
  const res = await fetch(`${API_BASE}${path}`, buildInit(options, token));
  return { res, payload: res.ok ? null : await readPayload(res) };
}

interface RefreshPayload {
  data?: { accessToken?: string; refreshToken?: string };
}

/**
 * Refresh token ile yeni access token alır; başarısızsa `null`.
 * Yenilenen token'lar localStorage'a yazılır (login ile aynı anahtarlar).
 */
async function requestNewAccessToken(): Promise<string | null> {
  if (typeof window === 'undefined') return null;
  const refreshToken = localStorage.getItem('refresh_token');
  if (!refreshToken) return null;

  try {
    const res = await fetch(`${API_BASE}/auth/refresh`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ refreshToken }),
    });
    if (!res.ok) return null;

    const payload = (await res.json().catch(() => null)) as RefreshPayload | null;
    const accessToken = payload?.data?.accessToken;
    if (!accessToken) return null;

    localStorage.setItem('access_token', accessToken);
    const nextRefreshToken = payload?.data?.refreshToken;
    if (nextRefreshToken) localStorage.setItem('refresh_token', nextRefreshToken);
    return accessToken;
  } catch {
    // Ağ hatası da yenileme başarısızlığıdır: çağıran oturumu kapatır.
    return null;
  }
}

let refreshInFlight: Promise<string | null> | null = null;

/**
 * Tek uçuşlu yenileme (#24): eşzamanlı 401'ler AYNI `POST /auth/refresh`
 * isteğini paylaşır — dört liste sayfası aynı anda 401 alsa bile tek yenileme
 * yapılır, tek kullanımlık refresh token'larda yarış oluşmaz.
 */
export function refreshAccessToken(): Promise<string | null> {
  if (!refreshInFlight) {
    refreshInFlight = requestNewAccessToken().finally(() => {
      refreshInFlight = null;
    });
  }
  return refreshInFlight;
}

/**
 * Tek veri yolu. 401'de EN FAZLA bir kez yeniler ve isteği bir kez tekrarlar;
 * yenileme başarısızsa oturumu temizleyip `/login`e yönlendirir (sonsuz döngü yok).
 */
export async function apiFetch<T>(path: string, options?: RequestInit): Promise<T> {
  let { res, payload } = await attempt(path, options, storedAccessToken());

  if (res.status === 401) {
    const refreshedToken = await refreshAccessToken();
    if (refreshedToken) {
      ({ res, payload } = await attempt(path, options, refreshedToken));
    }
    if (res.status === 401) {
      clearStoredSession();
      redirectToLogin();
    }
  }

  if (!res.ok) throw new ApiError(res.status, errorMessage(payload, res.status), payload);
  return res.json();
}

export interface UploadResponse {
  success: boolean;
  data: { url: string; originalName?: string; size?: number };
  timestamp?: string;
}

/**
 * AP-007 W2 — görsel yükleme (`POST /upload/single`).
 *
 * `apiFetch` kullanılamaz: o yardımcı `Content-Type: application/json` yazıyor,
 * multer ise multipart boundary'sini kendi okur (plan R6). Bu yüzden Content-Type
 * **bilerek gönderilmez** — boundary'yi `fetch` + `FormData` kurar. `Authorization`
 * korunur (uç `authenticate` arkasında); alan adı multer `.single('file')` ile sabit.
 */
export async function uploadFile(path: string, file: File): Promise<UploadResponse> {
  const token = storedAccessToken();
  const body = new FormData();
  body.append('file', file);
  const res = await fetch(`${API_BASE}${path}`, {
    method: 'POST',
    body,
    ...(token ? { headers: { Authorization: `Bearer ${token}` } } : {}),
  });
  if (!res.ok) {
    const payload = await readPayload(res);
    throw new ApiError(res.status, errorMessage(payload, res.status), payload);
  }
  return res.json();
}
