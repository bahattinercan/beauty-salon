'use client';

import { useCallback, useEffect, useRef, useState } from 'react';
import { Save, AlertTriangle, CheckCircle2 } from 'lucide-react';
import ThemeToggle from '@/components/ThemeToggle';
import { apiFetch } from '@/lib/api';
import PageHeader from '@/components/shell/PageHeader';
import Button from '@/components/ui/Button';
import { Card, CardHeader, CardBody } from '@/components/ui/Card';
import { Field, Input, Select, Toggle } from '@/components/ui/Field';
import { ErrorState, LoadingBlock } from '@/components/ui/States';
import { cx } from '@/lib/cx';
import { useI18n } from '@/providers/LocaleProvider';
import { LOCALE_STORAGE_KEY, parseLocaleMode, type LocaleMode } from '@/lib/i18n';

/**
 * #27 — yükleme aşaması. Form YALNIZ `ready` iken çizilir: `GET /settings`
 * başarısızken ekranda düzenlenebilir varsayılanlar kalsaydı, bir Kaydet tıklaması
 * canlı ayarların (giriş denemesi limiti, bildirimler, bakım modu) üzerine
 * varsayılanları yazardı.
 */
type LoadState = 'loading' | 'ready' | 'error';

/**
 * #44 — kaydetmeden önce doğrulanan alanlar. Panel kuralları API ile aynıdır:
 * `maxLoginAttempts` **1-10** arası tam sayı (bkz. apps/api settings.controller).
 *
 * Aralık neden dar: 0 girişi kilitler, çok büyük değer brute-force limitini
 * etkisiz kılar; kayıtlı varsayılan 5 ve bugüne kadarki değerler 1-10 aralığında.
 */
type SettingsField = 'platformName' | 'contactEmail' | 'supportPhone' | 'maxLoginAttempts';
type SettingsErrors = Partial<Record<SettingsField, string>>;

const MAX_LOGIN_ATTEMPTS_MIN = 1;
const MAX_LOGIN_ATTEMPTS_MAX = 10;
const PLATFORM_NAME_MIN = 2;
const PLATFORM_NAME_MAX = 100;
const EMAIL_PATTERN = /^[^\s@]+@[^\s@]+\.[^\s@]{2,}$/;
// '+90 555 123 45 67', '+902161234567', '0212 000 00 00'
const PHONE_PATTERN = /^\+?[0-9][0-9\s()-]{5,19}$/;

/** Alan id'leri `Field htmlFor` ile aynı: hata varsa ilk hatalı alana odaklanılır. */
const FIELD_IDS: Record<SettingsField, string> = {
  platformName: 'platform-name',
  contactEmail: 'contact-email',
  supportPhone: 'support-phone',
  maxLoginAttempts: 'max-attempts',
};

/** Dil kartındaki üç seçenek; etiket aktif dile göre `t()` ile basılır. */
const LANGUAGE_OPTIONS: { value: LocaleMode; labelKey: string }[] = [
  { value: 'system', labelKey: 'settings.fields.languageSystem' },
  { value: 'tr', labelKey: 'settings.fields.languageTr' },
  { value: 'en', labelKey: 'settings.fields.languageEn' },
];

/**
 * localStorage'daki geçerli dil tercihi (yoksa `null`). Sunucudaki `language`
 * değeri yalnız yerel tercih YOKKEN uygulanır — kullanıcı seçimi ezilmez.
 */
function readStoredLocaleMode(): LocaleMode | null {
  try {
    return parseLocaleMode(window.localStorage.getItem(LOCALE_STORAGE_KEY));
  } catch {
    /* private mode / storage kapalı: yerel tercih yok sayılır */
    return null;
  }
}

function ToggleRow({
  title,
  description,
  checked,
  onChange,
}: {
  title: string;
  description?: string;
  checked: boolean;
  onChange: (next: boolean) => void;
}) {
  return (
    <div className="flex items-start justify-between gap-3 py-3">
      <div className="min-w-0">
        <p className="text-sm font-semibold text-fg">{title}</p>
        {description ? <p className="mt-0.5 text-xs text-fg-muted">{description}</p> : null}
      </div>
      <Toggle checked={checked} onChange={onChange} label={title} />
    </div>
  );
}

export default function SettingsPage() {
  const { mode, setMode, t } = useI18n();

  // Sunucu dili bir kez, yalnızca yerel tercih yokken uygulanır. Yükleme effect'i
  // tek kez koştuğu için `setMode` ref üzerinden okunur (dil değişimi formu sıfırlamaz).
  const setModeRef = useRef(setMode);
  useEffect(() => {
    setModeRef.current = setMode;
  }, [setMode]);

  // Genel
  const [platformName, setPlatformName] = useState('Beauty Salon');
  const [contactEmail, setContactEmail] = useState('');
  const [supportPhone, setSupportPhone] = useState('');

  // Güvenlik — giriş denemesi limiti METİN olarak tutulur: `Number('')` NaN
  // üretip gövdede `null`a dönüşüyordu (#44).
  const [maxLoginAttempts, setMaxLoginAttempts] = useState('5');
  const [tokenDuration, setTokenDuration] = useState('30');
  const [rateLimitingEnabled, setRateLimitingEnabled] = useState(true);

  // Bildirimler
  const [emailNotificationsEnabled, setEmailNotificationsEnabled] = useState(true);
  const [newSalonNotificationsEnabled, setNewSalonNotificationsEnabled] = useState(true);
  const [newReviewNotificationsEnabled, setNewReviewNotificationsEnabled] = useState(true);

  // Bakım modu
  const [maintenanceModeEnabled, setMaintenanceModeEnabled] = useState(false);

  const [isSaving, setIsSaving] = useState(false);
  const [loadState, setLoadState] = useState<LoadState>('loading');
  const [loadError, setLoadError] = useState<string | null>(null);
  // #44 — alan hataları: geçersizken PUT hiç atılmaz.
  const [errors, setErrors] = useState<SettingsErrors>({});
  // Metin anahtar olarak tutulur: dil değişince bildirim de çevrilir.
  const [saveMessage, setSaveMessage] = useState<{
    type: 'success' | 'error';
    messageKey: string;
    detail?: string | null;
  } | null>(null);

  /**
   * Sunucu ayarlarını yükler. Başarılı olana kadar form çizilmez (#27).
   * `setState` yalnız `await` sonrasında yapılır (effect gövdesinde senkron
   * state yazımı yok — `react-hooks/set-state-in-effect`).
   */
  const loadSettings = useCallback(async () => {
    try {
      const { data } = await apiFetch<{ data: Record<string, unknown> }>('/settings');
      setPlatformName(String(data.platformName ?? 'Beauty Salon'));
      setContactEmail(String(data.contactEmail ?? ''));
      setSupportPhone(String(data.supportPhone ?? ''));
      setMaxLoginAttempts(String(data.maxLoginAttempts ?? 5));
      setTokenDuration(String(data.tokenDuration ?? '30'));
      setRateLimitingEnabled(Boolean(data.rateLimitingEnabled ?? true));
      setEmailNotificationsEnabled(Boolean(data.emailNotificationsEnabled ?? true));
      setNewSalonNotificationsEnabled(Boolean(data.newSalonNotificationsEnabled ?? true));
      setNewReviewNotificationsEnabled(Boolean(data.newReviewNotificationsEnabled ?? true));
      setMaintenanceModeEnabled(Boolean(data.maintenanceModeEnabled ?? false));

      // Sunucu dili yalnız yerel tercih yokken uygulanır (yerel seçim önceliklidir).
      const serverLanguage = parseLocaleMode(
        typeof data.language === 'string' ? data.language : null
      );
      if (serverLanguage && readStoredLocaleMode() === null) setModeRef.current(serverLanguage);

      setLoadError(null);
      setLoadState('ready');
    } catch (err: unknown) {
      setLoadError(err instanceof Error ? err.message : null);
      setLoadState('error');
    }
  }, []);

  useEffect(() => {
    void loadSettings();
  }, [loadSettings]);

  /** Yeniden dene: form ancak ikinci deneme BAŞARILI olursa açılır. */
  const retryLoad = () => {
    setLoadState('loading');
    setLoadError(null);
    void loadSettings();
  };

  /** Alanı düzenlerken yalnız o alanın hatasını temizler (diğerleri kalır). */
  const clearError = (field: SettingsField) => {
    setErrors((prev) => {
      if (!prev[field]) return prev;
      const next = { ...prev };
      delete next[field];
      return next;
    });
  };

  /** #44 — istemci doğrulaması; API aynı kuralları 400 ile uygular. */
  const validate = (): SettingsErrors => {
    const next: SettingsErrors = {};

    const name = platformName.trim();
    if (!name) {
      next.platformName = t('settings.validation.platformNameRequired');
    } else if (name.length < PLATFORM_NAME_MIN || name.length > PLATFORM_NAME_MAX) {
      next.platformName = t('settings.validation.platformNameLength', {
        min: PLATFORM_NAME_MIN,
        max: PLATFORM_NAME_MAX,
      });
    }

    const email = contactEmail.trim();
    if (!email) {
      next.contactEmail = t('settings.validation.contactEmailRequired');
    } else if (!EMAIL_PATTERN.test(email)) {
      next.contactEmail = t('settings.validation.contactEmailInvalid');
    }

    const phone = supportPhone.trim();
    if (phone && !PHONE_PATTERN.test(phone)) {
      next.supportPhone = t('settings.validation.supportPhoneInvalid');
    }

    const attempts = maxLoginAttempts.trim();
    if (!attempts) {
      next.maxLoginAttempts = t('settings.validation.maxLoginAttemptsRequired');
    } else if (!/^\d+$/.test(attempts) ||
      Number(attempts) < MAX_LOGIN_ATTEMPTS_MIN ||
      Number(attempts) > MAX_LOGIN_ATTEMPTS_MAX) {
      next.maxLoginAttempts = t('settings.validation.maxLoginAttemptsRange', {
        min: MAX_LOGIN_ATTEMPTS_MIN,
        max: MAX_LOGIN_ATTEMPTS_MAX,
      });
    }

    return next;
  };

  const handleSave = async () => {
    // Form yüklenmeden kaydetmek yok: varsayılanlar canlı ayarların üzerine yazılırdı.
    if (loadState !== 'ready') return;

    const nextErrors = validate();
    setErrors(nextErrors);
    const firstInvalid = (Object.keys(FIELD_IDS) as SettingsField[]).find(
      (field) => nextErrors[field]
    );
    if (firstInvalid) {
      // #44 — geçersiz form istek ATMAZ; hata alanın altında zaten görünür.
      setSaveMessage(null);
      document.getElementById(FIELD_IDS[firstInvalid])?.focus();
      return;
    }

    setIsSaving(true);
    try {
      await apiFetch('/settings', {
        method: 'PUT',
        body: JSON.stringify({
          platformName: platformName.trim(),
          contactEmail: contactEmail.trim(),
          supportPhone: supportPhone.trim(),
          maxLoginAttempts: Number(maxLoginAttempts.trim()),
          tokenDuration,
          rateLimitingEnabled,
          emailNotificationsEnabled,
          newSalonNotificationsEnabled,
          newReviewNotificationsEnabled,
          maintenanceModeEnabled,
          language: mode,
        }),
      });
      setSaveMessage({ type: 'success', messageKey: 'settings.saved' });
      setTimeout(() => setSaveMessage(null), 3000);
    } catch (err: unknown) {
      // Sunucunun mesajı gösterilir; yutulursa kullanıcı nedeni göremezdi.
      setSaveMessage({
        type: 'error',
        messageKey: 'settings.saveFailed',
        detail: err instanceof Error ? err.message : null,
      });
      setTimeout(() => setSaveMessage(null), 3000);
    } finally {
      setIsSaving(false);
    }
  };

  return (
    <>
      <PageHeader
        title={t('settings.title')}
        subtitle={t('settings.subtitle')}
        actions={
          // Kaydet yalnız yükleme BAŞARILI olduğunda var (#27).
          loadState === 'ready' ? (
            <Button size="sm" onClick={handleSave} disabled={isSaving}>
              <Save className="h-4 w-4" aria-hidden />
              {isSaving ? t('settings.saving') : t('settings.save')}
            </Button>
          ) : undefined
        }
      />

      {saveMessage ? (
        <div
          role="status"
          className={cx(
            'mb-4 flex items-start gap-3 rounded-card border p-4',
            saveMessage.type === 'success'
              ? 'border-success/30 bg-success/10 text-success'
              : 'border-error/30 bg-error/10 text-error'
          )}
        >
          {saveMessage.type === 'success' ? (
            <CheckCircle2 className="mt-0.5 h-5 w-5 shrink-0" aria-hidden />
          ) : (
            <AlertTriangle className="mt-0.5 h-5 w-5 shrink-0" aria-hidden />
          )}
          <p className="text-sm font-semibold">{saveMessage.detail ?? t(saveMessage.messageKey)}</p>
        </div>
      ) : null}

      {loadState === 'loading' ? (
        <LoadingBlock />
      ) : loadState === 'error' ? (
        // Form yerine hata + yeniden dene: düzenlenebilir varsayılan kalmaz.
        <ErrorState message={loadError ?? t('settings.loadFailed')} onRetry={retryLoad} />
      ) : (
        <>
          <div className="grid min-w-0 grid-cols-1 gap-4 xl:grid-cols-2">
        <Card>
          <CardHeader
            title={t('settings.sections.appearance')}
            description={t('settings.sections.appearanceDescription')}
          />
          <CardBody>
            <div className="flex flex-wrap items-center justify-between gap-3">
              <p className="text-sm text-fg-muted">{t('settings.sections.appearanceHint')}</p>
              <ThemeToggle />
            </div>
          </CardBody>
        </Card>

        <Card>
          <CardHeader
            title={t('settings.sections.language')}
            description={t('settings.sections.languageDescription')}
          />
          <CardBody>
            <Field label={t('settings.fields.language')} htmlFor="language">
              <Select
                id="language"
                value={mode}
                onChange={(e) => {
                  const next = parseLocaleMode(e.target.value);
                  if (next) setMode(next);
                }}
              >
                {LANGUAGE_OPTIONS.map((option) => (
                  <option key={option.value} value={option.value}>
                    {t(option.labelKey)}
                  </option>
                ))}
              </Select>
            </Field>
          </CardBody>
        </Card>

        <Card>
          <CardHeader title={t('settings.sections.general')} />
          <CardBody>
            <div className="space-y-4">
              <Field
                label={t('settings.fields.platformName')}
                htmlFor="platform-name"
                required
                error={errors.platformName}
              >
                <Input
                  id="platform-name"
                  value={platformName}
                  onChange={(e) => {
                    setPlatformName(e.target.value);
                    clearError('platformName');
                  }}
                />
              </Field>
              <Field
                label={t('settings.fields.contactEmail')}
                htmlFor="contact-email"
                required
                error={errors.contactEmail}
              >
                <Input
                  id="contact-email"
                  type="email"
                  value={contactEmail}
                  onChange={(e) => {
                    setContactEmail(e.target.value);
                    clearError('contactEmail');
                  }}
                  placeholder={t('settings.fields.contactEmailPlaceholder')}
                />
              </Field>
              <Field
                label={t('settings.fields.supportPhone')}
                htmlFor="support-phone"
                error={errors.supportPhone}
              >
                <Input
                  id="support-phone"
                  value={supportPhone}
                  onChange={(e) => {
                    setSupportPhone(e.target.value);
                    clearError('supportPhone');
                  }}
                  placeholder={t('settings.fields.supportPhonePlaceholder')}
                />
              </Field>
            </div>
          </CardBody>
        </Card>

        <Card>
          <CardHeader title={t('settings.sections.security')} />
          <CardBody>
            <div className="space-y-4">
              <Field
                label={t('settings.fields.maxLoginAttempts')}
                htmlFor="max-attempts"
                required
                hint={t('settings.fields.maxLoginAttemptsHint')}
                error={errors.maxLoginAttempts}
              >
                <Input
                  id="max-attempts"
                  type="number"
                  min={MAX_LOGIN_ATTEMPTS_MIN}
                  max={MAX_LOGIN_ATTEMPTS_MAX}
                  step={1}
                  value={maxLoginAttempts}
                  onChange={(e) => {
                    setMaxLoginAttempts(e.target.value);
                    clearError('maxLoginAttempts');
                  }}
                />
              </Field>
              <Field label={t('settings.fields.tokenDuration')} htmlFor="token-duration">
                <Select
                  id="token-duration"
                  value={tokenDuration}
                  onChange={(e) => setTokenDuration(e.target.value)}
                >
                  {['15', '30', '60', '120'].map((v) => (
                    <option key={v} value={v}>
                      {t('settings.fields.tokenDurationOption', { value: v, count: Number(v) })}
                    </option>
                  ))}
                </Select>
              </Field>
              <div className="divide-y divide-border">
                <ToggleRow
                  title={t('settings.fields.rateLimiting')}
                  description={t('settings.fields.rateLimitingDescription')}
                  checked={rateLimitingEnabled}
                  onChange={setRateLimitingEnabled}
                />
              </div>
            </div>
          </CardBody>
        </Card>

        <Card>
          <CardHeader title={t('settings.sections.notifications')} />
          <CardBody>
            <div className="divide-y divide-border">
              <ToggleRow
                title={t('settings.fields.emailNotifications')}
                description={t('settings.fields.emailNotificationsDescription')}
                checked={emailNotificationsEnabled}
                onChange={setEmailNotificationsEnabled}
              />
              <ToggleRow
                title={t('settings.fields.newSalonNotifications')}
                checked={newSalonNotificationsEnabled}
                onChange={setNewSalonNotificationsEnabled}
              />
              <ToggleRow
                title={t('settings.fields.newReviewNotifications')}
                checked={newReviewNotificationsEnabled}
                onChange={setNewReviewNotificationsEnabled}
              />
            </div>
          </CardBody>
        </Card>

        <Card className={cx(maintenanceModeEnabled && 'border-warning/40 bg-warning/8')}>
          <CardHeader
            title={t('settings.sections.maintenance')}
            description={t('settings.sections.maintenanceDescription')}
          />
          <CardBody>
            <ToggleRow
              title={t('settings.maintenance.active')}
              description={t('settings.maintenance.activeDescription')}
              checked={maintenanceModeEnabled}
              onChange={setMaintenanceModeEnabled}
            />
          </CardBody>
        </Card>
      </div>

      <div className="mt-4 flex justify-end">
        <Button onClick={handleSave} disabled={isSaving || loadState !== 'ready'}>
          <Save className="h-4 w-4" aria-hidden />
          {isSaving ? t('settings.saving') : t('settings.saveAll')}
        </Button>
      </div>
        </>
      )}
    </>
  );
}
