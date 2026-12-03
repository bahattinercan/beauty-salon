import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../app/theme/app_colors.dart';
import '../../core/l10n/app_strings.dart';
import '../../features/salon/data/salon_provider.dart';

/// #3 — Sahibin salonları arasında geçiş yapan kabuk şeridi.
///
/// Yerleşim: kabuk (`SalonMainScaffold`) ekranların ÜSTÜNDE ince bir bağlam şeridi
/// çizer; ekranların kendi `AppBar`'larına dokunulmaz (o dosyalar başka ellere ait
/// ve altı ekranda tekrar eden bir değişiklik olurdu).
///
/// Tek salonlu hesapta şerit **hiç çizilmez** (bugünkü sade gezinme korunur):
/// seçilecek ikinci salon yokken ölü bir düğme göstermek yanıltıcı olur.
class SalonSwitcherBar extends ConsumerWidget {
  const SalonSwitcherBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final salons = ref.watch(ownedSalonsProvider).asData?.value ?? const <SalonInfo>[];
    if (salons.length < 2) return const SizedBox.shrink();

    final selected = ref.watch(salonProvider).asData?.value;
    final c = AppColors.of(context);
    final s = S.of(context);

    return SafeArea(
      bottom: false,
      child: Material(
        color: c.surface,
        child: InkWell(
          key: const Key('salon-switcher'),
          onTap: () => _openSheet(context, ref, salons, selected?.id),
          child: Semantics(
            button: true,
            label: s.salonSwitcherHint,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
              child: Row(
                children: [
                  Icon(Icons.storefront_rounded, size: 18, color: c.primary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          selected?.name ?? s.salonSwitcherTitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: c.textPrimary,
                          ),
                        ),
                        Text(
                          s.salonSwitcherHint,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 11, color: c.textHint),
                        ),
                      ],
                    ),
                  ),
                  Icon(Icons.keyboard_arrow_down_rounded, size: 20, color: c.textSecondary),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _openSheet(
    BuildContext context,
    WidgetRef ref,
    List<SalonInfo> salons,
    String? selectedId,
  ) async {
    final c = AppColors.of(context);
    final s = S.of(context);

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: c.background,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      s.salonSwitcherTitle,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: c.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: salons.length,
                separatorBuilder: (_, _) => Divider(height: 1, color: c.divider),
                itemBuilder: (context, index) {
                  final salon = salons[index];
                  final isSelected = salon.id == selectedId;
                  return ListTile(
                    key: Key('salon-switcher-option-${salon.id}'),
                    leading: Icon(
                      Icons.storefront_rounded,
                      color: isSelected ? c.primary : c.textHint,
                    ),
                    title: Text(
                      salon.name,
                      style: TextStyle(
                        fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                        color: c.textPrimary,
                      ),
                    ),
                    subtitle: (salon.address == null || salon.address!.isEmpty)
                        ? null
                        : Text(salon.address!, style: TextStyle(color: c.textSecondary)),
                    trailing: isSelected
                        ? Icon(Icons.check_circle_rounded, color: c.primary)
                        : null,
                    onTap: () {
                      Navigator.of(sheetContext).pop();
                      // Seçim + kalıcılaştırma tek yerde: `selectSalon`.
                      ref.read(salonProvider.notifier).selectSalon(salon.id);
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
