'use client';

import { useEffect, useRef } from 'react';
import { X } from 'lucide-react';
import { cx } from '@/lib/cx';
import Button from '@/components/ui/Button';
import { useI18n } from '@/providers/LocaleProvider';

/**
 * #42 — odak geri verme. Panel kapandığında odak `<body>`'ye düşerse klavye/
 * ekran okuyucu kullanıcısı sayfanın başından yeniden sekmeye başlar (WCAG 2.4.3).
 * Bu yüzden açan kontrol açılış anında saklanır, kapanışta geri odaklanır.
 *
 * Tetikleyici satır silinmişse (ör. kategori silindi) kontrol DOM'dan çıkmış olur:
 * o durumda belgelenmiş yedek hedef sayfanın `<main>` bölgesidir. `<main>` doğal
 * bir odak hedefi değildir, bu yüzden (yoksa) `tabindex="-1"` eklenir ve kalıcı
 * bırakılır — programatik odaklanabilirlik sekme sırasına girmez.
 */
function restoreFocus(opener: HTMLElement | null): void {
  if (opener && opener.isConnected) {
    opener.focus({ preventScroll: true });
    return;
  }
  const fallback = document.querySelector<HTMLElement>('main, [role="main"]');
  if (!fallback) return;
  if (!fallback.hasAttribute('tabindex')) fallback.setAttribute('tabindex', '-1');
  fallback.focus({ preventScroll: true });
}

/** categories sayfasındaki satır içi modalin erişilebilir hâli. */
export default function Dialog({
  open,
  onClose,
  title,
  children,
  footer,
  size = 'md',
}: {
  open: boolean;
  onClose: () => void;
  title: string;
  children: React.ReactNode;
  footer?: React.ReactNode;
  size?: 'sm' | 'md' | 'lg';
}) {
  const panelRef = useRef<HTMLDivElement>(null);
  const openerRef = useRef<HTMLElement | null>(null);
  const { t } = useI18n();

  /**
   * Açan kontrolü yalnız `open` değişiminde yakala/geri ver: `onClose` kimliği her
   * render'da değişebilir (satır içi ok fonksiyonları), ona bağlanırsa effect her
   * tuş vuruşunda temizlenip odağı açana geri atardı.
   */
  useEffect(() => {
    if (!open) return;
    openerRef.current =
      document.activeElement instanceof HTMLElement ? document.activeElement : null;
    return () => {
      restoreFocus(openerRef.current);
      openerRef.current = null;
    };
  }, [open]);

  useEffect(() => {
    if (!open) return;
    const prev = document.body.style.overflow;
    document.body.style.overflow = 'hidden';
    const onKey = (e: KeyboardEvent) => {
      if (e.key === 'Escape') {
        onClose();
        return;
      }
      if (e.key !== 'Tab' || !panelRef.current) return;
      const f = panelRef.current.querySelectorAll<HTMLElement>(
        'a[href], button:not([disabled]), input, select, textarea, [tabindex]:not([tabindex="-1"])'
      );
      if (!f.length) return;
      const first = f[0];
      const last = f[f.length - 1];
      if (e.shiftKey && document.activeElement === first) {
        e.preventDefault();
        last.focus();
      } else if (!e.shiftKey && document.activeElement === last) {
        e.preventDefault();
        first.focus();
      }
    };
    document.addEventListener('keydown', onKey);
    panelRef.current?.querySelector<HTMLElement>('input, select, textarea, button')?.focus();
    return () => {
      document.body.style.overflow = prev;
      document.removeEventListener('keydown', onKey);
    };
  }, [open, onClose]);

  if (!open) return null;

  const width = { sm: 'max-w-md', md: 'max-w-xl', lg: 'max-w-3xl' }[size];

  return (
    <div className="fixed inset-0 z-50 overflow-y-auto p-4">
      <button
        type="button"
        aria-label={t('ui.dialog.close')}
        onClick={onClose}
        className="fixed inset-0 h-full w-full cursor-default bg-fg/45"
      />
      <div
        ref={panelRef}
        role="dialog"
        aria-modal="true"
        aria-label={title}
        tabIndex={-1}
        className={cx(
          'relative mx-auto my-4 w-full rounded-card border border-border bg-surface shadow-raised',
          width
        )}
      >
        <div className="flex items-start justify-between gap-3 border-b border-border p-4 sm:p-6">
          <h2 className="font-display text-lg font-bold text-fg">{title}</h2>
          <Button variant="ghost" size="icon-sm" onClick={onClose} aria-label={t('ui.dialog.close')}>
            <X className="h-4 w-4" aria-hidden />
          </Button>
        </div>
        <div className="p-4 sm:p-6">{children}</div>
        {footer ? (
          <div className="flex flex-wrap items-center justify-end gap-2 border-t border-border p-4 sm:p-6">
            {footer}
          </div>
        ) : null}
      </div>
    </div>
  );
}
