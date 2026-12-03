'use client';

import { Monitor, Moon, Sun } from 'lucide-react';
import { useTheme, type Theme } from '@/providers/ThemeProvider';
import { useI18n } from '@/providers/LocaleProvider';

/**
 * #29 — etiketler `shell.theme.*` anahtarlarından çözülür: tema seçici kabuğun
 * tek çevrilmemiş kontrolüydü (Türkçe literal + `aria-label="Tema"`).
 */
const OPTIONS: { value: Theme; labelKey: string; Icon: typeof Sun }[] = [
  { value: 'light', labelKey: 'shell.theme.light', Icon: Sun },
  { value: 'dark', labelKey: 'shell.theme.dark', Icon: Moon },
  { value: 'system', labelKey: 'shell.theme.system', Icon: Monitor },
];

export default function ThemeToggle({ className = '' }: { className?: string }) {
  const { theme, setTheme, mounted } = useTheme();
  const { t } = useI18n();

  return (
    <div
      role="radiogroup"
      aria-label={t('shell.theme.label')}
      className={`flex items-center gap-1 rounded-pill border border-border bg-surface-variant p-1 ${className}`}
    >
      {OPTIONS.map(({ value, labelKey, Icon }) => {
        const active = mounted && theme === value;
        const label = t(labelKey);
        return (
          <button
            key={value}
            type="button"
            role="radio"
            aria-checked={active}
            aria-label={label}
            title={label}
            onClick={() => setTheme(value)}
            className={`flex min-h-11 min-w-11 flex-1 items-center justify-center rounded-pill px-3 transition-colors md:min-h-8 ${
              active
                ? 'bg-surface text-primary shadow-card'
                : 'text-fg-subtle hover:text-fg-muted'
            }`}
          >
            <Icon className="h-4 w-4" />
          </button>
        );
      })}
    </div>
  );
}
