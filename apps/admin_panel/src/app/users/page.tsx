'use client';

import { useCallback, useEffect, useMemo, useState } from 'react';
import { Loader2, Power, PowerOff, Search } from 'lucide-react';
import { apiFetch, isUnauthorized } from '@/lib/api';
import PageHeader from '@/components/shell/PageHeader';
import Button from '@/components/ui/Button';
import DataTable, { type Column } from '@/components/ui/DataTable';
import Pagination from '@/components/ui/Pagination';
import Badge, {
  StatusBadge,
  USER_ROLE,
  ROLE_LABEL_KEYS,
  localizeStatusMap,
} from '@/components/ui/Badge';
import Tabs from '@/components/ui/Tabs';
import Dialog from '@/components/ui/Dialog';
import { Input } from '@/components/ui/Field';
import { ErrorState } from '@/components/ui/States';
import useDebouncedValue from '@/lib/useDebouncedValue';
import type { Locale } from '@/lib/i18n';
import type { UserRole } from '@/lib/enums';
import { useI18n } from '@/providers/LocaleProvider';

interface ApiUser {
  id: string;
  fullName: string;
  email: string;
  phone: string | null;
  role: UserRole;
  isActive: boolean;
  isVerified: boolean;
  createdAt: string;
}

interface ApiResponse {
  success: boolean;
  data: {
    data: ApiUser[];
    meta: { total: number; page: number; limit: number; totalPages: number };
  };
}

const ITEMS_PER_PAGE = 10;

function initials(fullName: string): string {
  const parts = fullName.trim().split(' ');
  return (parts.length >= 2 ? parts[0][0] + parts[1][0] : fullName[0] || '?').toUpperCase();
}

function formatDate(dateString: string, locale: Locale = 'tr'): string {
  return new Date(dateString).toLocaleDateString(locale, {
    year: 'numeric',
    month: 'long',
    day: 'numeric',
  });
}

type Filter = 'ALL' | Exclude<UserRole, 'ADMIN'>;

export default function UsersPage() {
  const { locale, t } = useI18n();
  // Rol etiketleri paylaşılan `USER_ROLE` haritasından; ton orada kalır, etiket
  // `pages.users.roles.*` sözlüğünden aktif dile çevrilir. Anahtar başına elle girdi
  // yok: yeni rol eklenirse `src/lib/enums.ts` ve `ROLE_LABEL_KEYS` derlemeyi kırar.
  const roleMap = useMemo(() => localizeStatusMap(USER_ROLE, t, ROLE_LABEL_KEYS), [t]);
  const [searchQuery, setSearchQuery] = useState('');
  const [filter, setFilter] = useState<Filter>('ALL');
  const [currentPage, setCurrentPage] = useState(1);
  const [reloadKey, setReloadKey] = useState(0);
  const [users, setUsers] = useState<ApiUser[]>([]);
  const [totalPages, setTotalPages] = useState(1);
  const [totalCount, setTotalCount] = useState(0);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);
  const [togglingId, setTogglingId] = useState<string | null>(null);
  const [confirmTarget, setConfirmTarget] = useState<ApiUser | null>(null);
  const [notice, setNotice] = useState<{ kind: 'success' | 'error'; text: string } | null>(null);

  // Arama 300ms debounce (salons/reviews deseni): girdi takılmaz, istek gecikmiş
  // değerle atılır. Rol filtresi anında uygulanır.
  const debouncedSearch = useDebouncedValue(searchQuery.trim(), 300);

  /**
   * #28 — filtre SUNUCUDA: `search`/`role` istek parametresidir, istemci yalnız
   * o sayfanın dilimini süzmez. Böylece `meta.total` filtrelenmiş kümenin sayısı
   * olur ve başlıktaki sayı tabloyla çelişmez.
   */
  const apiQuery = useMemo(() => {
    const params = new URLSearchParams({
      page: String(currentPage),
      limit: String(ITEMS_PER_PAGE),
    });
    if (debouncedSearch) params.set('search', debouncedSearch);
    if (filter !== 'ALL') params.set('role', filter);
    return params.toString();
  }, [currentPage, debouncedSearch, filter]);

  /** "Eşleşme yok" boş durumu yalnız filtre açıkken anlamlı; filtresizde genel boş mesaj basılır. */
  const hasFilters = debouncedSearch !== '' || filter !== 'ALL';

  const fetchUsers = useCallback(
    async (search: string, signal: AbortSignal) => {
      try {
        setLoading(true);
        setError(null);
        const res = await apiFetch<ApiResponse>(`/users?${search}`, { signal });
        // İptal edilen istek state yazmaz: yavaş cevap yeni filtreyi ezmesin.
        if (signal.aborted) return;
        if (res.success && res.data) {
          setUsers(res.data.data || []);
          setTotalPages(res.data.meta.totalPages);
          setTotalCount(res.data.meta.total);
        }
      } catch (err: unknown) {
        if (signal.aborted) return;
        // 401: `apiFetch` oturumu temizleyip /login'e yönlendirdi (#24).
        if (isUnauthorized(err)) return;
        setError(err instanceof Error ? err.message : t('pages.users.errorLoad'));
      } finally {
        if (!signal.aborted) setLoading(false);
      }
    },
    [t]
  );

  useEffect(() => {
    const controller = new AbortController();
    void fetchUsers(apiQuery, controller.signal);
    return () => controller.abort();
  }, [apiQuery, fetchUsers, reloadKey]);

  /** Filtre değişimi sayfayı 1'e döndürür: daraltma sayfa 5'te kalırsa boş dilim görünür. */
  const changeSearch = (value: string) => {
    setSearchQuery(value);
    setCurrentPage(1);
  };

  const changeFilter = (value: Filter) => {
    setFilter(value);
    setCurrentPage(1);
  };

  const handleToggleStatus = async (user: ApiUser) => {
    const willDeactivate = user.isActive;
    try {
      setTogglingId(user.id);
      setNotice(null);
      await apiFetch(`/users/${user.id}/toggle-active`, { method: 'PATCH' });
      setUsers((prev) => prev.map((u) => (u.id === user.id ? { ...u, isActive: !u.isActive } : u)));
      setConfirmTarget(null);
      setNotice({
        kind: 'success',
        text: willDeactivate
          ? t('pages.users.noticeDeactivated', { name: user.fullName })
          : t('pages.users.noticeActivated', { name: user.fullName }),
      });
    } catch (err: unknown) {
      // #30 — `alert()` yok: hata sayfanın canlı bölgesinden duyurulur, diyalog
      // açık kalır (kullanıcı tekrar deneyebilir ya da vazgeçebilir).
      setNotice({
        kind: 'error',
        text: err instanceof Error ? err.message : t('pages.users.errorToggle'),
      });
    } finally {
      setTogglingId(null);
    }
  };

  // Diyalog kapanışları sabit referans: `Dialog` effect'i `onClose` kimliğine bağlı.
  const closeConfirm = useCallback(() => setConfirmTarget(null), []);

  const rowActions = (user: ApiUser) => (
    <Button
      variant={user.isActive ? 'danger' : 'outline'}
      size="sm"
      // #30 — tek tıkla PATCH yok: önce onay diyaloğu açılır.
      onClick={() => setConfirmTarget(user)}
      aria-haspopup="dialog"
      disabled={togglingId === user.id}
    >
      {togglingId === user.id ? (
        <Loader2 className="h-4 w-4 animate-spin" aria-hidden />
      ) : user.isActive ? (
        <PowerOff className="h-4 w-4" aria-hidden />
      ) : (
        <Power className="h-4 w-4" aria-hidden />
      )}
      {user.isActive ? t('pages.users.deactivate') : t('pages.users.activate')}
    </Button>
  );

  const columns: Column<ApiUser>[] = [
    {
      key: 'user',
      header: t('pages.users.columns.user'),
      mobile: 'primary',
      cell: (u) => (
        <div className="flex min-w-0 items-center gap-3">
          <span className="grid h-9 w-9 shrink-0 place-items-center rounded-pill bg-primary-solid text-xs font-bold text-on-primary">
            {initials(u.fullName)}
          </span>
          <div className="min-w-0">
            <div className="truncate font-semibold text-fg">{u.fullName}</div>
            <div className="truncate text-xs text-fg-muted">{u.email}</div>
          </div>
        </div>
      ),
    },
    {
      key: 'phone',
      header: t('pages.users.columns.phone'),
      mobile: 'meta',
      cell: (u) => <span className="tnum text-fg-muted">{u.phone ?? '—'}</span>,
    },
    {
      key: 'role',
      header: t('pages.users.columns.role'),
      cell: (u) => <StatusBadge map={roleMap} value={u.role} />,
    },
    {
      key: 'createdAt',
      header: t('pages.users.columns.createdAt'),
      cell: (u) => <span className="text-fg-muted">{formatDate(u.createdAt, locale)}</span>,
    },
    {
      key: 'status',
      header: t('pages.users.columns.status'),
      cell: (u) => (
        <Badge tone={u.isActive ? 'success' : 'error'}>
          {u.isActive ? t('pages.users.statusActive') : t('pages.users.statusInactive')}
        </Badge>
      ),
    },
    {
      key: 'actions',
      header: t('pages.users.columns.actions'),
      align: 'right',
      mobile: false,
      cell: (u) => <div className="flex justify-end">{rowActions(u)}</div>,
    },
  ];

  return (
    <>
      <PageHeader
        title={t('pages.users.title')}
        subtitle={t('pages.users.subtitle', { count: totalCount })}
        actions={
          <Button variant="outline" size="sm" onClick={() => setReloadKey((key) => key + 1)}>
            {t('pages.users.refresh')}
          </Button>
        }
      />

      <div className="mb-4 flex flex-col gap-3">
        <Input
          icon={Search}
          value={searchQuery}
          onChange={(e) => changeSearch(e.target.value)}
          placeholder={t('pages.users.searchPlaceholder')}
          aria-label={t('pages.users.searchAriaLabel')}
        />
        <Tabs<Filter>
          ariaLabel={t('pages.users.filterAriaLabel')}
          value={filter}
          onChange={changeFilter}
          items={[
            { value: 'ALL', label: t('pages.users.filterAll') },
            { value: 'CUSTOMER', label: t('pages.users.filterCustomers') },
            { value: 'SALON_OWNER', label: t('pages.users.filterSalonOwners') },
          ]}
        />
      </div>

      {/* #30 — canlı bölge HER ZAMAN DOM'da: başarı da hata da aynı yerden duyurulur, `alert()` yok. */}
      <p
        role="status"
        aria-live="polite"
        className={
          notice
            ? notice.kind === 'error'
              ? 'mb-3 text-sm text-error'
              : 'mb-3 text-sm text-fg-muted'
            : 'sr-only'
        }
      >
        {notice?.text ?? ''}
      </p>

      {error ? (
        <ErrorState message={error} onRetry={() => setReloadKey((key) => key + 1)} />
      ) : null}

      <DataTable<ApiUser>
        rows={users}
        columns={columns}
        rowKey={(u) => u.id}
        loading={loading}
        actions={rowActions}
        minWidthClass="min-w-[42rem]"
        emptyTitle={hasFilters ? t('pages.users.emptyTitle') : undefined}
        emptyDescription={hasFilters ? t('pages.users.emptyDescription') : undefined}
      />

      <Pagination page={currentPage} totalPages={totalPages} onPage={setCurrentPage} />

      {/* #30 — onay diyaloğu: `PATCH /users/:id/toggle-active` yalnız buradan gider. */}
      <Dialog
        open={confirmTarget !== null}
        onClose={closeConfirm}
        title={
          confirmTarget?.isActive
            ? t('pages.users.confirmDeactivateTitle')
            : t('pages.users.confirmActivateTitle')
        }
        size="sm"
        footer={
          <>
            <Button variant="ghost" onClick={closeConfirm} disabled={togglingId !== null}>
              {t('pages.users.cancel')}
            </Button>
            <Button
              variant={confirmTarget?.isActive ? 'danger' : 'primary'}
              disabled={togglingId !== null}
              onClick={() => {
                if (confirmTarget) void handleToggleStatus(confirmTarget);
              }}
            >
              {togglingId !== null ? (
                <Loader2 className="h-4 w-4 animate-spin" aria-hidden />
              ) : null}
              {confirmTarget?.isActive
                ? t('pages.users.confirmDeactivate')
                : t('pages.users.confirmActivate')}
            </Button>
          </>
        }
      >
        <p className="text-sm text-fg-muted">
          <span className="font-semibold text-fg">{confirmTarget?.fullName}</span>{' '}
          {t('pages.users.confirmBody')}
        </p>
      </Dialog>
    </>
  );
}
