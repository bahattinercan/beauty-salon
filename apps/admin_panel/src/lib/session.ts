'use client';

import { useMemo, useSyncExternalStore } from 'react';

// Uzantı bilinçli (`.ts`): bu modül `node --test` altında da yükleniyor ve Node
// ESM uzantısız göreli yolu çözmez (tsconfig `allowImportingTsExtensions`).
import { apiFetch } from './api.ts';
import { clearStoredSession } from './routeGuard.ts';

export interface StoredUser {
  fullName?: string;
  email?: string;
  role?: string;
}

const subscribeNoop = () => () => {};
const getEmptySnapshot = () => '';

/**
 * localStorage'daki oturucu kullaniciyi hydration'siz okur.
 * Render sirasinda dogrudan localStorage okumak SSR/CSR metin farki yaratir;
 * useEffect ile state'e kopyalamak da react-hooks/set-state-in-effect kuralina
 * takiilir. useSyncExternalStore + sabit sunucu snapshot'i ikisini de cozer.
 */
export function useStoredUser(): StoredUser | null {
  const raw = useSyncExternalStore(
    subscribeNoop,
    () => (typeof window === 'undefined' ? '' : localStorage.getItem('user') ?? ''),
    getEmptySnapshot
  );
  return useMemo(() => {
    if (!raw) return null;
    try {
      return JSON.parse(raw) as StoredUser;
    } catch {
      return null;
    }
  }, [raw]);
}

export function clearSession() {
  clearStoredSession();
}

export interface LogoutRouter {
  push: (href: string) => void;
}

/**
 * Çıkış (#25): önce sunucudaki refresh token'ı iptal eder (`POST /auth/logout`),
 * sonra yerel oturumu siler ve `/login`e gider.
 *
 * Sıra kritik: `clearSession()` önce çağrılsaydı istek access token'sız çıkardı,
 * API 401 dönerdi ve refresh token sunucuda GEÇERLİ kalırdı — kopyalanmış bir
 * token "çıkış yaptım" dendikten sonra da yeni access token üretmeye devam
 * ediyordu. Ağ hatası çıkışı engellemez: `finally` her durumda yerel oturumu
 * kapatır (kullanıcı panelde kilitli kalmaz).
 */
export async function signOut(router?: LogoutRouter): Promise<void> {
  try {
    await apiFetch('/auth/logout', { method: 'POST' });
  } catch {
    // Sunucuya ulaşılamadı/iptal başarısız: yerel çıkış `finally`de yapılır.
  } finally {
    clearSession();
    router?.push('/login');
  }
}
