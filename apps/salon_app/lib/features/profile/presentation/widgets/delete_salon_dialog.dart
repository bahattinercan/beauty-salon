import 'package:flutter/material.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../core/l10n/app_strings.dart';
import '../../../salon/data/salon_provider.dart';

/// #23 — Yıkıcı işlem onayı: salon adı birebir yazılmadan silme düğmesi açılmaz.
///
/// Metinler `S`'den gelir (#21) ve gövde, çalışan/hizmet/randevu kayıtlarına ne
/// olacağını açıkça söyler. `onConfirmed` yalnız doğrulama geçtiğinde çağrılır.
class DeleteSalonDialog extends StatefulWidget {
  final SalonInfo salon;
  final Future<void> Function() onConfirmed;

  const DeleteSalonDialog({
    super.key,
    required this.salon,
    required this.onConfirmed,
  });

  @override
  State<DeleteSalonDialog> createState() => _DeleteSalonDialogState();
}

class _DeleteSalonDialogState extends State<DeleteSalonDialog> {
  final _confirmCtrl = TextEditingController();
  bool _busy = false;

  bool get _matches => _confirmCtrl.text.trim() == widget.salon.name.trim();

  @override
  void dispose() {
    _confirmCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final c = AppColors.of(context);

    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(2)),
      title: Text(s.deleteSalonTitle),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(s.deleteSalonBody),
          const SizedBox(height: 14),
          TextField(
            key: const Key('delete-salon-confirm'),
            controller: _confirmCtrl,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: s.deleteSalonConfirmHint(widget.salon.name),
              border: const OutlineInputBorder(),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context),
          child: Text(s.cancel),
        ),
        ElevatedButton(
          key: const Key('delete-salon-submit'),
          style: ElevatedButton.styleFrom(backgroundColor: c.error),
          onPressed: (!_matches || _busy)
              ? null
              : () async {
                  setState(() => _busy = true);
                  Navigator.pop(context);
                  await widget.onConfirmed();
                },
          child: Text(s.delete, style: TextStyle(color: c.onPrimary)),
        ),
      ],
    );
  }
}
