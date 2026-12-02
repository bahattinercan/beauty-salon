'use client';

import { useEffect, useState } from 'react';
import { usePathname } from 'next/navigation';
import { apiFetch } from '@/lib/api';
import { clearStoredSession, isAdminRole, redirectToLogin } from '@/lib/routeGuard';
import { LoadingBlock } from '@/components/ui/States';

/** Doğrulama sürecinin üç durumu: bekliyor / geçti / geçmedi. */
type GuardStatus = 'checking' | 'allowed' | 'denied';

/**
 * #26 — panel kabuğunun tek oturum/rol kapısı.
 *
 * Eskiden dört sayfa kendi `localStorage.getItem('access_token')` kontrolünü
 * taşıyordu, üç sayfa hiç taşımıyordu ve rol yalnız login anında bakılıyordu.
 * Burada tek yerden:
 *   1. access token yoksa `/login`e gidilir (hiç admin isteği atılmaz),
 *   2. rol, login anındaki localStorage kopyasından DEĞİL, canlı
 *      `GET /users/me` yanıtından okunur — rolü alınmış yönetici panelde kalmaz,
 *   3. ilk doğrulama bitene kadar çocuklar (kabuk + gezinme + sayfa) HİÇ çizilmez;
 *      yetkisiz oturum admin isteği de tetiklemez.
 *
 * `pathname` bağımlılığı bilinçli: her gezinmede rol yeniden sorulur. `setState`
 * çağrıları yalnız `await` sonrasında yapılır (effect gövdesinde senkron state
 * yazımı yok — `react-hooks/set-state-in-effect`).
 */
export default function RequireAdmin({ children }: { children: React.ReactNode }) {
  const pathname = usePathname();
  const [status, setStatus] = useState<GuardStatus>('checking');

  useEffect(() => {
    let cancelled = false;

    const verify = async () => {
      const token = typeof window === 'undefined' ? null : localStorage.getItem('access_token');
      if (!token) {
        // Durum 'checking' kalır: sayfa zaten `/login`e gidiyor.
        redirectToLogin();
        return;
      }

      try {
        const res = await apiFetch<{ data?: { role?: string } }>('/users/me');
        if (cancelled) return;
        if (!isAdminRole(res?.data?.role)) {
          clearStoredSession();
          setStatus('denied');
          redirectToLogin();
          return;
        }
        setStatus('allowed');
      } catch {
        // 401'de oturumu `apiFetch` zaten kapatıp `/login`e yönlendirdi.
        // Diğer hatalarda (ağ/500) kapıyı kapatmak yöneticiyi kilitler; yetkinin
        // son sözü API'de olduğu için geçici hatada içerik gösterilir.
        if (!cancelled) setStatus('allowed');
      }
    };

    void verify();
    return () => {
      cancelled = true;
    };
  }, [pathname]);

  if (status !== 'allowed') return <LoadingBlock />;
  return <>{children}</>;
}
