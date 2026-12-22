import 'package:flutter/services.dart';
import 'package:home_os_mobile/features/households/household_gateway.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';

/// Shared dialog showing a household's invitation code and optional QR code.
class InviteHouseholdDialog extends StatefulWidget {
  const InviteHouseholdDialog({
    super.key,
    required this.household,
    this.initialShowQr = false,
  });

  final Household household;
  final bool initialShowQr;

  @override
  State<InviteHouseholdDialog> createState() => _InviteHouseholdDialogState();
}

class _InviteHouseholdDialogState extends State<InviteHouseholdDialog> {
  bool _copied = false;
  late bool _showQr;

  @override
  void initState() {
    super.initState();
    _showQr = widget.initialShowQr;
  }

  Future<void> _copyCode() async {
    await Clipboard.setData(ClipboardData(text: widget.household.inviteCode));
    if (mounted) {
      setState(() => _copied = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return AlertDialog(
      key: const Key('invite_dialog'),
      title: Text('Invitar a ${widget.household.name}'),
      content: SizedBox(
        width: 300,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Código de invitación',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: theme.scaffoldBackgroundColor,
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(color: colors.outlineVariant),
                      ),
                      child: Text(
                        widget.household.inviteCode,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                          letterSpacing: 2,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    key: const Key('copy_invite_code_button'),
                    tooltip: 'Copiar código',
                    onPressed: _copyCode,
                    icon: const Icon(Icons.copy),
                  ),
                ],
              ),
              if (_copied) ...[
                const SizedBox(height: 8),
                Text(
                  'Código copiado.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.primary,
                  ),
                ),
              ],
              const SizedBox(height: 16),
              if (_showQr) ...[
                Center(
                  child: Container(
                    key: const Key('invite_qr_view'),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: colors.outlineVariant),
                    ),
                    child: SizedBox(
                      width: 180,
                      height: 180,
                      child: QrImageView(
                        data: widget.household.inviteCode,
                        size: 180,
                        backgroundColor: Colors.white,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
              ],
              OutlinedButton.icon(
                key: const Key('toggle_invite_qr_button'),
                onPressed: () => setState(() => _showQr = !_showQr),
                icon: const Icon(Icons.qr_code),
                label: Text(_showQr ? 'Ocultar QR' : 'Mostrar código QR'),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cerrar'),
        ),
      ],
    );
  }
}
