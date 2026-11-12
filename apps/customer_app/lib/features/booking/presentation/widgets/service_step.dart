import 'package:flutter/material.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../core/l10n/app_strings.dart';
import '../../../../core/utils/time_format.dart';
import '../../../../core/widgets/category_icon.dart';
import '../providers/booking_provider.dart';

class ServiceBar extends StatelessWidget {
  final BookingState state;

  const ServiceBar({super.key, required this.state});

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final services = state.services;
    if (services.isEmpty) return const SizedBox.shrink();

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: colors.primary,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  services.length == 1 ? services.first.name : state.servicesLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      color: Colors.white, fontSize: 14, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 2),
                Text(
                  '${services.length} ${S.of(context).bookingServiceCountSuffix}'
                  ' • ${formatDuration(state.totalDurationMinutes)}',
                  style: const TextStyle(color: Colors.white70, fontSize: 12),
                ),
              ],
            ),
          ),
          Text(
            '${state.totalPrice.toStringAsFixed(0)} ₺',
            style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
          ),
        ],
      ),
    );
  }
}

class ServiceStep extends StatelessWidget {
  final BookingState state;
  final ValueChanged<int> onSelect;

  const ServiceStep({super.key, required this.state, required this.onSelect});

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final s = S.of(context);
    final services = state.salon.services;

    if (services.isEmpty) return Center(child: Text(s.bookingNoServices));

    final header = Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
      child: Text(
        s.bookingSelectServices,
        style: TextStyle(fontSize: 13, color: colors.textSecondary),
      ),
    );

    final list = ListView.builder(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
      itemCount: services.length,
      itemBuilder: (context, i) {
        final service = services[i];
        final isSelected = state.isServiceSelected(i);
        final atLimit = !isSelected && state.serviceIndexes.length >= maxServicesPerBooking;

        return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: GestureDetector(
            // Seçim sırası korunur; sınıra ulaşınca yeni hizmet eklenemez
            onTap: atLimit ? null : () => onSelect(i),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: isSelected ? colors.primary.withValues(alpha: 0.06) : colors.surface,
                borderRadius: BorderRadius.circular(4),
                border: Border.all(
                  color: isSelected ? colors.primary : Colors.transparent,
                  width: 2,
                ),
                boxShadow: [
                  BoxShadow(
                    color: colors.shadowCard,
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: isSelected ? colors.primary : colors.secondary,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Icon(
                      categoryIcon(service.categoryName ?? ''),
                      color: isSelected ? colors.onPrimary : colors.primary,
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          service.name,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: isSelected ? colors.primary : colors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            Icon(Icons.access_time, size: 14, color: colors.textSecondary),
                            const SizedBox(width: 4),
                            Text(
                              formatDuration(service.durationMinutes),
                              style: TextStyle(fontSize: 12, color: colors.textSecondary),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  Text(
                    '${service.price.toStringAsFixed(0)} ₺',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: isSelected ? colors.primary : colors.textPrimary,
                    ),
                  ),
                  const SizedBox(width: 8),
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 200),
                    child: isSelected
                        ? Icon(Icons.check_box,
                            color: colors.primary, size: 24, key: const ValueKey(true))
                        : Icon(Icons.check_box_outline_blank,
                            color: atLimit ? colors.textHint.withValues(alpha: 0.4) : colors.textHint,
                            size: 24,
                            key: const ValueKey(false)),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );

    return Column(
      children: [
        header,
        Expanded(child: list),
      ],
    );
  }
}
