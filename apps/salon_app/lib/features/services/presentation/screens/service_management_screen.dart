import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../core/l10n/app_strings.dart';
import '../../../../core/l10n/error_text.dart';
import '../../../../core/utils/number_parse.dart';
import '../../../../core/widgets/state_view.dart';
import '../../data/services_provider.dart';

class ServiceManagementScreen extends ConsumerWidget {
  const ServiceManagementScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = AppColors.of(context);
    final s = S.of(context);
    final servicesAsync = ref.watch(servicesProvider);

    return Scaffold(
      appBar: AppBar(title: Text(s.serviceManagement)),
      body: servicesAsync.when(
        loading: () => const SkeletonList(count: 4, itemHeight: 90),
        error: (e, _) => ErrorState(
          message: errorText(s, e),
          onRetry: () => ref.read(servicesProvider.notifier).refresh(),
        ),
        data: (services) {
          final grouped = <String, List<SalonService>>{};
          for (final svc in services) {
            final cat = svc.categoryName ?? s.otherCategory;
            grouped.putIfAbsent(cat, () => []).add(svc);
          }

          return RefreshIndicator(
            onRefresh: () => ref.read(servicesProvider.notifier).refresh(),
            child: services.isEmpty
                ? EmptyState(message: s.noServicesYet, icon: Icons.add_circle_outline)
                : ListView(
                    padding: const EdgeInsets.all(20),
                    children: grouped.entries.map((entry) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Text(entry.key, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                decoration: BoxDecoration(color: c.secondary, borderRadius: BorderRadius.circular(6)),
                                child: Text('${entry.value.length}', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: c.primary)),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          ...entry.value.map((service) => Padding(
                                padding: const EdgeInsets.only(bottom: 10),
                                child: _ServiceCard(
                                  service: service,
                                  onToggle: () => ref.read(servicesProvider.notifier).editService(service.id, {'isActive': !service.isActive}),
                                  onDelete: () => _confirmDelete(context, ref, service, s),
                                  onEdit: () => _showServiceForm(context, ref, existing: service),
                                ),
                              )),
                          const SizedBox(height: 8),
                        ],
                      );
                    }).toList(),
                  ),
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showServiceForm(context, ref),
        backgroundColor: c.primary,
        icon: Icon(Icons.add, color: c.onPrimary),
        label: Text(s.addService, style: TextStyle(color: c.onPrimary, fontWeight: FontWeight.w600)),
      ),
    );
  }

  void _confirmDelete(BuildContext context, WidgetRef ref, SalonService service, S s) {
    final c = AppColors.of(context);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(2)),
        title: Text(s.deleteServiceTitle),
        content: Text(s.deleteServiceBody(service.name)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(s.cancel)),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(ctx);
              try {
                await ref.read(servicesProvider.notifier).delete(service.id);
              } catch (e) {
                if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errorText(s, e)), backgroundColor: AppColors.of(context).error));
              }
            },
            style: ElevatedButton.styleFrom(backgroundColor: c.error),
            child: Text(s.delete, style: TextStyle(color: c.onPrimary)),
          ),
        ],
      ),
    );
  }

  void _showServiceForm(BuildContext context, WidgetRef ref, {SalonService? existing}) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _ServiceFormSheet(existing: existing, ref: ref),
    );
  }
}

class _ServiceCard extends StatelessWidget {
  final SalonService service;
  final VoidCallback onToggle;
  final VoidCallback onDelete;
  final VoidCallback onEdit;

  const _ServiceCard({required this.service, required this.onToggle, required this.onDelete, required this.onEdit});

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final s = S.of(context);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: service.isActive ? c.surfaceVariant : c.error.withValues(alpha: 0.2)),
        boxShadow: [BoxShadow(color: c.shadowCard, blurRadius: 8, offset: const Offset(0, 2))],
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(service.name, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                    if (!service.isActive) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(color: c.error.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(4)),
                        child: Text(s.inactive, style: TextStyle(fontSize: 10, color: c.error, fontWeight: FontWeight.w600)),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Icon(Icons.access_time, size: 12, color: c.textSecondary),
                    const SizedBox(width: 3),
                    Text('${service.durationMinutes} ${s.minAbbr}', style: TextStyle(fontSize: 12, color: c.textSecondary)),
                    const SizedBox(width: 12),
                    Icon(Icons.attach_money, size: 12, color: c.textSecondary),
                    Text('${service.price.toStringAsFixed(0)} ₺', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: c.primary)),
                  ],
                ),
                if (service.description != null && service.description!.trim().isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    service.description!.trim(),
                    style: TextStyle(fontSize: 12, color: c.textSecondary),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ],
            ),
          ),
          PopupMenuButton<String>(
            onSelected: (v) {
              if (v == 'edit') onEdit();
              if (v == 'toggle') onToggle();
              if (v == 'delete') onDelete();
            },
            itemBuilder: (_) => [
              PopupMenuItem(value: 'edit', child: Text(s.edit)),
              PopupMenuItem(value: 'toggle', child: Text(service.isActive ? s.setInactive : s.setActive)),
              PopupMenuItem(value: 'delete', child: Text(s.delete, style: TextStyle(color: c.error))),
            ],
          ),
        ],
      ),
    );
  }
}

class _ServiceFormSheet extends StatefulWidget {
  final SalonService? existing;
  final WidgetRef ref;
  const _ServiceFormSheet({this.existing, required this.ref});

  @override
  State<_ServiceFormSheet> createState() => _ServiceFormSheetState();
}

/// #22 — doğrulama sınırları (API'nin kabul ettiği aralıkla aynı).
const int kServiceDurationMin = 5;
const int kServiceDurationMax = 480;
const double kServicePriceMin = 0;

class _ServiceFormSheetState extends State<_ServiceFormSheet> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _priceCtrl = TextEditingController();
  final _durationCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  String? _selectedCategoryId;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    if (widget.existing != null) {
      _nameCtrl.text = widget.existing!.name;
      _priceCtrl.text = widget.existing!.price.toStringAsFixed(0);
      _durationCtrl.text = '${widget.existing!.durationMinutes}';
      _descCtrl.text = widget.existing!.description ?? '';
      _selectedCategoryId = widget.existing!.categoryId;
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose(); _priceCtrl.dispose(); _durationCtrl.dispose(); _descCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final c = context.colors;
    final categoriesAsync = widget.ref.watch(categoriesProvider);

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Container(
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(2)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              margin: const EdgeInsets.only(top: 12),
              width: 40, height: 4,
              decoration: BoxDecoration(color: c.textHint, borderRadius: BorderRadius.circular(2)),
            ),
            Padding(
              padding: const EdgeInsets.all(20),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(widget.existing == null ? s.addService : s.editServiceTitle,
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold)),
                  IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(context)),
                ],
              ),
            ),
            Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Form(
                key: _formKey,
                autovalidateMode: AutovalidateMode.onUserInteraction,
                child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextFormField(
                    controller: _nameCtrl,
                    decoration: InputDecoration(labelText: s.serviceName, prefixIcon: const Icon(Icons.spa_outlined)),
                    textInputAction: TextInputAction.next,
                    validator: (value) => _validateName(s, value),
                  ),
                  const SizedBox(height: 14),
                  categoriesAsync.when(
                    loading: () => const LinearProgressIndicator(minHeight: 2),
                    // #20 — kategori listesi alınamazsa sessiz kutu değil, açıklama.
                    error: (e, _) => InlineError(
                      message: errorText(s, e),
                      onRetry: () => widget.ref.invalidate(categoriesProvider),
                    ),
                    data: (cats) => DropdownButtonFormField<String>(
                      initialValue: _selectedCategoryId,
                      decoration: InputDecoration(labelText: s.category, prefixIcon: const Icon(Icons.category_outlined)),
                      items: cats.map((cat) => DropdownMenuItem(value: cat.id, child: Text(cat.name))).toList(),
                      onChanged: (v) => setState(() => _selectedCategoryId = v),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _durationCtrl,
                          decoration: InputDecoration(labelText: s.durationMin, prefixIcon: const Icon(Icons.timer_outlined)),
                          keyboardType: TextInputType.number,
                          validator: (value) => _validateDuration(s, value),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: TextFormField(
                          controller: _priceCtrl,
                          decoration: InputDecoration(labelText: s.priceLabel, prefixIcon: const Icon(Icons.attach_money)),
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          validator: (value) => _validatePrice(s, value),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: _descCtrl,
                    decoration: InputDecoration(labelText: s.descriptionOptional),
                    maxLines: 2,
                  ),
                  const SizedBox(height: 24),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: _saving ? null : _save,
                      child: _saving
                          ? SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: c.onPrimary))
                          : Text(s.save),
                    ),
                  ),
                  const SizedBox(height: 20),
                ],
                ),
              ),
            )),
          ],
        ),
      ),
    );
  }

  /// Ad: zorunlu ve en az 2 karakter.
  String? _validateName(S s, String? value) {
    final name = (value ?? '').trim();
    if (name.isEmpty) return s.nameRequired;
    if (name.length < 2) return s.nameMinLength;
    return null;
  }

  /// Süre: zorunlu, tam sayı, 5-480 dk. Eski `?? 30` sessiz varsayılanı kaldırıldı.
  String? _validateDuration(S s, String? value) {
    final raw = (value ?? '').trim();
    if (raw.isEmpty) return s.durationRequired;
    final parsed = int.tryParse(raw);
    if (parsed == null || parsed < kServiceDurationMin || parsed > kServiceDurationMax) {
      return s.durationRange(kServiceDurationMin, kServiceDurationMax);
    }
    return null;
  }

  /// Fiyat: zorunlu, negatif olamaz; virgül ondalık ayırıcı kabul edilir.
  String? _validatePrice(S s, String? value) {
    final raw = (value ?? '').trim();
    if (raw.isEmpty) return s.priceRequired;
    final parsed = parseDecimal(raw);
    if (parsed == null || parsed.isNaN || parsed < kServicePriceMin) {
      return s.priceInvalid(kServicePriceMin);
    }
    return null;
  }

  Future<void> _save() async {
    // #22 — geçersiz form kaydetmez ve istek atmaz.
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final duration = int.parse(_durationCtrl.text.trim());
    final price = parseDecimal(_priceCtrl.text.trim())!;
    setState(() => _saving = true);
    final data = {
      'name': _nameCtrl.text.trim(),
      if (_selectedCategoryId != null) 'categoryId': _selectedCategoryId,
      'durationMinutes': duration,
      'price': price,
      if (_descCtrl.text.trim().isNotEmpty) 'description': _descCtrl.text.trim(),
    };
    try {
      if (widget.existing == null) {
        await widget.ref.read(servicesProvider.notifier).create(data);
      } else {
        await widget.ref.read(servicesProvider.notifier).editService(widget.existing!.id, data);
      }
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        final s = S.of(context);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errorText(s, e)), backgroundColor: AppColors.of(context).error));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }
}
