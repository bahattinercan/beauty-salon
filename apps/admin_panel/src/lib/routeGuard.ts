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
