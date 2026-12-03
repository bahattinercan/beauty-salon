import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../core/l10n/app_strings.dart';
import '../../../../core/l10n/error_text.dart';
import '../../../../core/utils/number_parse.dart';
import '../../../../core/widgets/state_view.dart';
import '../../data/products_provider.dart';

/// Keys the screen and its form are driven with from widget tests.
class ProductScreenKeys {
  const ProductScreenKeys._();

  static const addButton = Key('product-add-button');
  static const nameField = Key('product-name-field');
  static const priceField = Key('product-price-field');
  static const stockField = Key('product-stock-field');
  static const categoryField = Key('product-category-field');
  static const descriptionField = Key('product-description-field');
  static const saveButton = Key('product-save-button');
  static Key menu(String id) => Key('product-menu-$id');
  static Key editAction(String id) => Key('product-edit-$id');
  static Key deactivateAction(String id) => Key('product-deactivate-$id');
  static const confirmDeactivate = Key('product-confirm-deactivate');
}

/// Validation bounds, kept in step with what the API accepts
/// (`updateProductValidator`: price >= 0, stockQuantity >= 0 integer).
const int kProductNameMinLength = 2;
const double kProductPriceMin = 0;
const int kProductStockMin = 0;

class ProductManagementScreen extends ConsumerWidget {
  const ProductManagementScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = AppColors.of(context);
    final s = S.of(context);
    final productsAsync = ref.watch(productsProvider);

    return Scaffold(
      appBar: AppBar(title: Text(s.productManagement)),
      body: productsAsync.when(
        loading: () => const SkeletonList(count: 4, itemHeight: 90),
        error: (e, _) => ErrorState(
          message: errorText(s, e),
          onRetry: () => ref.read(productsProvider.notifier).refresh(),
        ),
        data: (products) => RefreshIndicator(
          onRefresh: () => ref.read(productsProvider.notifier).refresh(),
          child: products.isEmpty
              ? EmptyState(message: s.noProductsYet, icon: Icons.inventory_2_outlined)
              : ListView.builder(
                  padding: const EdgeInsets.all(20),
                  itemCount: products.length,
                  itemBuilder: (context, index) {
                    final product = products[index];
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _ProductCard(
                        product: product,
                        onEdit: () => _showProductForm(context, ref, existing: product),
                        onDeactivate: () => _confirmDeactivate(context, ref, product, s),
                      ),
                    );
                  },
                ),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        key: ProductScreenKeys.addButton,
        onPressed: () => _showProductForm(context, ref),
        backgroundColor: c.primary,
        icon: Icon(Icons.add, color: c.onPrimary),
        label: Text(s.addProduct, style: TextStyle(color: c.onPrimary, fontWeight: FontWeight.w600)),
      ),
    );
  }

  void _confirmDeactivate(BuildContext context, WidgetRef ref, SalonProduct product, S s) {
    final c = AppColors.of(context);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(2)),
        title: Text(s.deactivateProductTitle),
        content: Text(s.deactivateProductBody(product.name)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(s.cancel)),
          ElevatedButton(
            key: ProductScreenKeys.confirmDeactivate,
            onPressed: () async {
              Navigator.pop(ctx);
              try {
                await ref.read(productsProvider.notifier).deactivate(product.id);
                if (context.mounted) {
                  ScaffoldMessenger.of(context)
                      .showSnackBar(SnackBar(content: Text(s.productDeactivated)));
                }
              } catch (e) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                    content: Text(errorText(s, e)),
                    backgroundColor: AppColors.of(context).error,
                  ));
                }
              }
            },
            style: ElevatedButton.styleFrom(backgroundColor: c.error),
            child: Text(s.setInactive, style: TextStyle(color: c.onPrimary)),
          ),
        ],
      ),
    );
  }

  void _showProductForm(BuildContext context, WidgetRef ref, {SalonProduct? existing}) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _ProductFormSheet(existing: existing, ref: ref),
    );
  }
}

class _ProductCard extends StatelessWidget {
  final SalonProduct product;
  final VoidCallback onEdit;
  final VoidCallback onDeactivate;

  const _ProductCard({
    required this.product,
    required this.onEdit,
    required this.onDeactivate,
  });

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final s = S.of(context);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: c.surfaceVariant),
        boxShadow: [BoxShadow(color: c.shadowCard, blurRadius: 8, offset: const Offset(0, 2))],
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(product.name, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Icon(Icons.payments_outlined, size: 12, color: c.textSecondary),
                    const SizedBox(width: 3),
                    Text('${product.price.toStringAsFixed(0)} ₺',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: c.primary)),
                    const SizedBox(width: 12),
                    Icon(Icons.inventory_2_outlined, size: 12, color: c.textSecondary),
                    const SizedBox(width: 3),
                    Text(s.stockCount(product.stockQuantity),
                        style: TextStyle(fontSize: 12, color: c.textSecondary)),
                  ],
                ),
                if (product.hasCategory) ...[
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: c.secondary,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(product.category!.trim(),
                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: c.primary)),
                  ),
                ],
                if (product.hasDescription) ...[
                  const SizedBox(height: 6),
                  Text(
                    product.description!.trim(),
                    style: TextStyle(fontSize: 12, color: c.textSecondary),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ],
            ),
          ),
          PopupMenuButton<String>(
            key: ProductScreenKeys.menu(product.id),
            onSelected: (value) {
              if (value == 'edit') onEdit();
              if (value == 'deactivate') onDeactivate();
            },
            itemBuilder: (_) => [
              PopupMenuItem(
                key: ProductScreenKeys.editAction(product.id),
                value: 'edit',
                child: Text(s.edit),
              ),
              PopupMenuItem(
                key: ProductScreenKeys.deactivateAction(product.id),
                value: 'deactivate',
                child: Text(s.setInactive, style: TextStyle(color: c.error)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ProductFormSheet extends StatefulWidget {
  final SalonProduct? existing;
  final WidgetRef ref;

  const _ProductFormSheet({this.existing, required this.ref});

  @override
  State<_ProductFormSheet> createState() => _ProductFormSheetState();
}

class _ProductFormSheetState extends State<_ProductFormSheet> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _priceCtrl = TextEditingController();
  final _stockCtrl = TextEditingController();
  final _categoryCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    if (existing == null) {
      _stockCtrl.text = '0';
    } else {
      _nameCtrl.text = existing.name;
      _priceCtrl.text = existing.price.toStringAsFixed(0);
      _stockCtrl.text = '${existing.stockQuantity}';
      _categoryCtrl.text = existing.category ?? '';
      _descCtrl.text = existing.description ?? '';
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _priceCtrl.dispose();
    _stockCtrl.dispose();
    _categoryCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final c = AppColors.of(context);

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
              width: 40,
              height: 4,
              decoration: BoxDecoration(color: c.textHint, borderRadius: BorderRadius.circular(2)),
            ),
            Padding(
              padding: const EdgeInsets.all(20),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    widget.existing == null ? s.addProduct : s.editProductTitle,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
                  ),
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
                        key: ProductScreenKeys.nameField,
                        controller: _nameCtrl,
                        decoration: InputDecoration(
                          labelText: s.productName,
                          prefixIcon: const Icon(Icons.inventory_2_outlined),
                        ),
                        textInputAction: TextInputAction.next,
                        validator: (value) => _validateName(s, value),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: TextFormField(
                              key: ProductScreenKeys.priceField,
                              controller: _priceCtrl,
                              decoration: InputDecoration(
                                labelText: s.priceLabel,
                                prefixIcon: const Icon(Icons.attach_money),
                              ),
                              keyboardType: const TextInputType.numberWithOptions(decimal: true),
                              validator: (value) => _validatePrice(s, value),
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: TextFormField(
                              key: ProductScreenKeys.stockField,
                              controller: _stockCtrl,
                              decoration: InputDecoration(
                                labelText: s.stockLabel,
                                prefixIcon: const Icon(Icons.numbers),
                              ),
                              keyboardType: TextInputType.number,
                              validator: (value) => _validateStock(s, value),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      TextFormField(
                        key: ProductScreenKeys.categoryField,
                        controller: _categoryCtrl,
                        decoration: InputDecoration(
                          labelText: s.productCategoryLabel,
                          prefixIcon: const Icon(Icons.category_outlined),
                        ),
                        textInputAction: TextInputAction.next,
                      ),
                      const SizedBox(height: 14),
                      TextFormField(
                        key: ProductScreenKeys.descriptionField,
                        controller: _descCtrl,
                        decoration: InputDecoration(labelText: s.descriptionOptional),
                        maxLines: 2,
                      ),
                      const SizedBox(height: 24),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton(
                          key: ProductScreenKeys.saveButton,
                          onPressed: _saving ? null : _save,
                          child: _saving
                              ? SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(strokeWidth: 2, color: c.onPrimary),
                                )
                              : Text(s.save),
                        ),
                      ),
                      const SizedBox(height: 20),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Name: required, at least [kProductNameMinLength] characters.
  String? _validateName(S s, String? value) {
    final name = (value ?? '').trim();
    if (name.isEmpty) return s.nameRequired;
    if (name.length < kProductNameMinLength) return s.nameMinLength;
    return null;
  }

  /// Price: required, not negative; a comma decimal separator is accepted.
  String? _validatePrice(S s, String? value) {
    final raw = (value ?? '').trim();
    if (raw.isEmpty) return s.priceRequired;
    final parsed = parseDecimal(raw);
    if (parsed == null || parsed.isNaN || parsed < kProductPriceMin) {
      return s.priceInvalid(kProductPriceMin);
    }
    return null;
  }

  /// Stock: required, non-negative integer.
  String? _validateStock(S s, String? value) {
    final raw = (value ?? '').trim();
    if (raw.isEmpty) return s.stockRequired;
    final parsed = int.tryParse(raw);
    if (parsed == null || parsed < kProductStockMin) return s.stockInvalid(kProductStockMin);
    return null;
  }

  Future<void> _save() async {
    // An invalid form does not save and does not reach the API.
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final price = parseDecimal(_priceCtrl.text.trim())!;
    final stock = int.parse(_stockCtrl.text.trim());
    final category = _categoryCtrl.text.trim();
    final description = _descCtrl.text.trim();
    setState(() => _saving = true);

    final data = {
      'name': _nameCtrl.text.trim(),
      'price': price,
      'stockQuantity': stock,
      // PATCH only touches the fields it receives; sending the empty string
      // would store an empty category instead of clearing it, so blank input
      // is sent as null only when editing an existing value.
      if (category.isNotEmpty) 'category': category,
      if (category.isEmpty && widget.existing?.hasCategory == true) 'category': null,
      if (description.isNotEmpty) 'description': description,
      if (description.isEmpty && widget.existing?.hasDescription == true) 'description': null,
    };

    try {
      if (widget.existing == null) {
        await widget.ref.read(productsProvider.notifier).create(data);
      } else {
        await widget.ref.read(productsProvider.notifier).editProduct(widget.existing!.id, data);
      }
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        final s = S.of(context);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(errorText(s, e)),
          backgroundColor: AppColors.of(context).error,
        ));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }
}
