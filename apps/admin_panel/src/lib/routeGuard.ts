/**
 * Oturum düşünce yapılacaklar — bağımlılıksız yardımcılar (#24, #26).
 *
 * Neden ayrı dosya: bu plumbling'i BİRDEN çok katman kullanıyor
 * (`lib/api.ts` 401 sonrası, `lib/session.ts` çıkış, `middleware.ts` çerez
 * kontrolü, `RequireAdmin`). `session.ts` React import ettiği için middleware
 * onu yükleyemez; bu yüzden burada React/Next importu YOK.
 */

/** Sunucunun okuyabildiği oturum işareti (localStorage'ı middleware göremez). */
export const ADMIN_SESSION_COOKIE = 'admin_session';

/** Panelin kabul ettiği tek rol. API tarafı da `authorize('ADMIN')` uygular. */
export const ADMIN_ROLE = 'ADMIN';

export function isAdminRole(role: string | null | undefined): boolean {
  return role === ADMIN_ROLE;
}

/**
 * localStorage'daki oturum anahtarlarını siler. `document.cookie` temizliği
 * `clearSessionCookie` ile ayrı yapılır: bu fonksiyon sunucu tarafında da
 * (window yokken) güvenle çağrılabilir.
 */
export function clearStoredSession(): void {
  if (typeof window === 'undefined') return;
  localStorage.removeItem('access_token');
  localStorage.removeItem('refresh_token');
  localStorage.removeItem('user');
  clearSessionCookie();
}

/**
 * Oturum işareti çerezini yazar (#26). Değer ROLDÜR: middleware sunucu tarafında
 * `ADMIN` dışındaki bir oturumu hiç içeri almaz. httpOnly DEĞİL — token'lar hâlâ
 * localStorage'da; bu çerez yalnız yönlendirme kararı için bir işarettir.
 */
export function setSessionCookie(role: string): void {
  if (typeof document === 'undefined') return;
  document.cookie = `${ADMIN_SESSION_COOKIE}=${role}; Path=/; SameSite=Lax`;
}

export function clearSessionCookie(): void {
  if (typeof document === 'undefined') return;
  document.cookie = `${ADMIN_SESSION_COOKIE}=; Path=/; Max-Age=0; SameSite=Lax`;
}

/** Giriş sayfası tek public yoldur; guard ona dokunmaz. */
export const PUBLIC_PATHS: readonly string[] = ['/login'];

export type RouteGuardDecision = { type: 'allow' } | { type: 'redirect'; to: string };

/**
 * Yönlendirme kararı — SAF fonksiyon (#26). `middleware.ts` bunu `request.cookies`
 * ile çağırır, testler doğrudan çağırır.
 *
 * Kural: public yol her zaman açık; diğer tüm yollar `admin_session` çerezinde
 * ADMIN rolü taşımalıdır. localStorage'daki `role` BURADA kullanılmaz (middleware
 * onu göremez) — rolün canlı doğrulaması `RequireAdmin` içindeki `/users/me`
 * çağrısıyla yapılır.
 */
export function decideRouteGuard({
  pathname,
  sessionRole,
}: {
  pathname: string;
  sessionRole: string | null | undefined;
}): RouteGuardDecision {
  if (PUBLIC_PATHS.some((path) => pathname === path || pathname.startsWith(`${path}/`))) {
    return { type: 'allow' };
  }
  if (!isAdminRole(sessionRole)) return { type: 'redirect', to: '/login' };
  return { type: 'allow' };
}

/**
 * `/login`e tam sayfa yönlendirme. Tam sayfa bilinçli: oturum düştüğünde
 * bellekteki tüm admin state'i (provider'lar, tablolar) sıfırlanır.
 */
export function redirectToLogin(): void {
  if (typeof window === 'undefined') return;
  const target = window.location as
    | { replace?: (url: string) => void; assign?: (url: string) => void; href?: string }
    | undefined;
  if (!target) return;
  if (typeof target.replace === 'function') {
    target.replace('/login');
    return;
  }
  if (typeof target.assign === 'function') {
    target.assign('/login');
    return;
  }
  target.href = '/login';
}
