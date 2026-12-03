'use client';

import { cloneElement, createContext, isValidElement, useContext, useId } from 'react';
import { cx } from '@/lib/cx';
import type { LucideIcon } from 'lucide-react';

/**
 * #31 — `Field` hata ve ipucu metnini kontrole bağlar: id üretimi, `role="alert"`,
 * `aria-describedby`, `aria-invalid` ve `aria-required` TEK yerde kurulur.
 *
 * İki tüketim yolu var:
 * 1. Tek elemanlı çocuk (`<Field htmlFor="x"><Input /></Field>`) → `Field` çocuğu
 *    klonlayıp bağı kendisi kurar; sayfa çağrısında ek wiring YOK.
 * 2. Bileşik çocuk (VideoField / ImageField gibi kendi durum satırını çizen
 *    alanlar) → `useFieldControl()` ile aynı bağı devralır.
 */
export type FieldControlProps = {
  id?: string;
  'aria-describedby'?: string;
  'aria-invalid'?: true;
  'aria-required'?: true;
};

const FieldContext = createContext<{ control: FieldControlProps } | null>(null);

/** `Field` dışında da güvenli: bağ yoksa boş nesne döner (tek başına render patlamaz). */
export function useFieldControl(extraDescribedBy?: string): FieldControlProps {
  const control = useContext(FieldContext)?.control ?? {};
  const describedBy = joinIds(extraDescribedBy, control['aria-describedby']);
  return describedBy ? { ...control, 'aria-describedby': describedBy } : control;
}

/** "a b" + "b c" → "a b c": çağıranın kendi id'si ezilmez, tekrar da yazılmaz. */
function joinIds(...values: unknown[]): string | undefined {
  const ids = values
    .flatMap((value) => String(value ?? '').split(/\s+/))
    .map((id) => id.trim())
    .filter(Boolean);
  const unique = ids.filter((id, index) => ids.indexOf(id) === index);
  return unique.length ? unique.join(' ') : undefined;
}

/**
 * Bileşik alanların (VideoField / ImageField) gizli dosya girdisi: `Field` bağını
 * devralır, çağıran `aria-*` yazmaz. `statusId` alanın kendi durum satırıdır.
 */
export function FieldFileInput({
  statusId,
  ref,
  ...rest
}: React.InputHTMLAttributes<HTMLInputElement> & {
  statusId?: string;
  ref?: React.Ref<HTMLInputElement>;
}) {
  const control = useFieldControl(statusId);
  return <input {...control} {...rest} ref={ref} />;
}

/** Etiket + açıklama + hata; tüm formların tek ölçüsü. */
export function Field({
  label,
  htmlFor,
  hint,
  error,
  required,
  className,
  children,
}: {
  label: string;
  htmlFor?: string;
  hint?: string;
  error?: string | null;
  required?: boolean;
  className?: string;
  children: React.ReactNode;
}) {
  // `htmlFor` verilmese de kontrol ile etiket eşleşsin diye kararlı bir id üretilir.
  // Çocuğun kendi id'si varsa etiket ona bağlanır (yoksa `htmlFor` boşa düşerdi).
  const autoId = useId();
  const childId =
    isValidElement<Record<string, unknown>>(children) &&
    typeof children.props.id === 'string' &&
    children.props.id
      ? (children.props.id as string)
      : undefined;
  const controlId = childId ?? htmlFor ?? autoId;
  const errorId = `${controlId}-error`;
  const hintId = `${controlId}-hint`;
  const invalid = Boolean(error);

  const control: FieldControlProps = {
    id: controlId,
    'aria-describedby': invalid ? errorId : hint ? hintId : undefined,
    ...(invalid ? { 'aria-invalid': true as const } : {}),
    ...(required ? { 'aria-required': true as const } : {}),
  };

  // Tek elemanlı çocuk: bağ klonlanarak kurulur (çağıran sayfa hiçbir şey yazmaz).
  const content =
    isValidElement<Record<string, unknown>>(children) && !Array.isArray(children)
      ? cloneElement(children, {
          ...control,
          id: (typeof children.props.id === 'string' && children.props.id) || control.id,
          'aria-describedby': joinIds(
            children.props['aria-describedby'],
            control['aria-describedby']
          ),
          'aria-invalid': invalid ? true : children.props['aria-invalid'],
        })
      : children;

  return (
    <div className={cx('space-y-1.5', className)}>
      <label htmlFor={controlId} className="block text-sm font-semibold text-fg">
        {label}
        {required ? (
          <span className="ml-1 text-error" aria-hidden>
            *
          </span>
        ) : null}
      </label>
      <FieldContext.Provider value={{ control }}>{content}</FieldContext.Provider>
      {error ? (
        <p id={errorId} role="alert" className="text-sm text-error">
          {error}
        </p>
      ) : hint ? (
        <p id={hintId} className="text-sm text-fg-muted">
          {hint}
        </p>
      ) : null}
    </div>
  );
}

const CONTROL =
  'min-h-11 w-full rounded-field border border-border-strong bg-surface px-3 text-sm text-fg ' +
  'placeholder:text-fg-subtle focus:border-primary focus:outline-none focus:ring-2 focus:ring-primary/25 ' +
  'disabled:cursor-not-allowed disabled:opacity-60';

export function Input({
  icon: Icon,
  className,
  ...rest
}: React.InputHTMLAttributes<HTMLInputElement> & { icon?: LucideIcon }) {
  if (!Icon) return <input className={cx(CONTROL, className)} {...rest} />;
  return (
    <div className={cx('relative', className)}>
      <Icon className="pointer-events-none absolute left-3 top-1/2 h-4 w-4 -translate-y-1/2 text-fg-subtle" aria-hidden />
      <input className={cx(CONTROL, 'pl-9')} {...rest} />
    </div>
  );
}

export function Select({
  className,
  children,
  ...rest
}: React.SelectHTMLAttributes<HTMLSelectElement>) {
  return (
    <select className={cx(CONTROL, 'appearance-none pr-8', className)} {...rest}>
      {children}
    </select>
  );
}

export function Textarea({
  className,
  ...rest
}: React.TextareaHTMLAttributes<HTMLTextAreaElement>) {
  return <textarea className={cx(CONTROL, 'min-h-24 py-2', className)} {...rest} />;
}

/**
 * Ayarlar sayfasının anahtarı. Dokunma hedefi ≥44px olsun diye tıklanabilir
 * öğe 44px yüksekliğinde bir butondur; 28px'lik görsel ray içindedir.
 */
export function Toggle({
  checked,
  onChange,
  label,
}: {
  checked: boolean;
  onChange: (next: boolean) => void;
  label: string;
}) {
  return (
    <button
      type="button"
      role="switch"
      aria-checked={checked}
      aria-label={label}
      onClick={() => onChange(!checked)}
      className="flex min-h-11 w-14 shrink-0 items-center justify-start"
    >
      <span
        className={cx(
          'relative block h-7 w-12 rounded-pill transition-colors',
          checked ? 'bg-success' : 'bg-border-strong'
        )}
        aria-hidden
      >
        <span
          className={cx(
            'absolute left-0.5 top-0.5 h-6 w-6 rounded-pill bg-surface shadow-card transition-transform',
            checked && 'translate-x-5'
          )}
        />
      </span>
    </button>
  );
}
