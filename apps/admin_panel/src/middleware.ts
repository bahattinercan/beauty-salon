import { NextResponse, type NextRequest } from 'next/server';
import { ADMIN_SESSION_COOKIE, decideRouteGuard } from '@/lib/routeGuard';

/**
 * #26 — sunucu tarafı admin kapısı.
 *
 * Neden middleware: panelde oturum kontrolü yoktu; `/`, `/users` ve `/settings`
 * oturumsuz açılıyor, kabuk ve gezinme basılıyor, sayfalar 401 yiyordu. Dört
 * sayfada kopyalanmış `localStorage.getItem('access_token')` kontrolü de yeni
 * eklenen rotayı korumuyordu. Karar mantığı `lib/routeGuard.ts` içinde SAF
 * fonksiyon olarak durur (test edilebilir); bu dosya yalnız Next adapter'idir.
 *
 * Not: token'lar localStorage'da olduğu için middleware yalnız `admin_session`
 * işaret çerezini okuyabilir. Yetkinin SON sözü API'dedir (`authorize('ADMIN')`);
 * buradaki kapı, panelin taşıyamayacağı ekranı hiç yüklememesini sağlar.
 */
export function middleware(request: NextRequest) {
  const decision = decideRouteGuard({
    pathname: request.nextUrl.pathname,
    sessionRole: request.cookies.get(ADMIN_SESSION_COOKIE)?.value ?? null,
  });

  if (decision.type === 'redirect') {
    const url = request.nextUrl.clone();
    url.pathname = decision.to;
    url.search = '';
    return NextResponse.redirect(url);
  }

  return NextResponse.next();
}

/**
 * `/login` her zaman açık; Next'in kendi varlıkları ve statik dosyalar kapı dışı.
 * (API çağrıları tarayıcıdan `NEXT_PUBLIC_API_URL`e gider, bu origin'e değil.)
 */
export const config = {
  matcher: ['/((?!login|_next/static|_next/image|favicon.ico|.*\\.[a-zA-Z0-9]+$).*)'],
};
