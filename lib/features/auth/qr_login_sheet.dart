import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:units/core/services/haptics.dart';
import 'package:units/core/auth/untis_qr.dart';
import 'package:units/core/theme/app_theme.dart';
import 'package:units/core/widgets/common.dart';
import 'package:units/l10n/l10n.dart';
import 'package:units/state/app_scope.dart';

/// The camera scanner exists on phones and macOS; elsewhere the link is pasted.
bool get qrCameraSupported =>
    !kIsWeb &&
    const {TargetPlatform.android, TargetPlatform.iOS, TargetPlatform.macOS}.contains(defaultTargetPlatform);

/// Sign in with the WebUntis "data access" QR code (or its pasted link).
Future<void> showQrLogin(BuildContext context, {bool camera = true}) {
  final controller = AppScope.read(context);
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    constraints: const BoxConstraints(maxWidth: 520),
    builder: (_) => AppScope(
      controller: controller,
      child: _QrLoginSheet(camera: camera && qrCameraSupported),
    ),
  );
}

class _QrLoginSheet extends StatefulWidget {
  const _QrLoginSheet({required this.camera});

  final bool camera;

  @override
  State<_QrLoginSheet> createState() => _QrLoginSheetState();
}

class _QrLoginSheetState extends State<_QrLoginSheet> {
  final _link = TextEditingController();
  UntisQrData? _data;
  bool _invalid = false;
  bool _submitting = false;
  bool _failed = false;

  @override
  void dispose() {
    _link.dispose();
    super.dispose();
  }

  void _read(String raw) {
    final data = UntisQrData.parse(raw);
    setState(() {
      _data = data;
      _invalid = data == null && raw.trim().isNotEmpty;
    });
  }

  Future<void> _paste() async {
    final clip = await Clipboard.getData(Clipboard.kTextPlain);
    final text = clip?.text ?? '';
    _link.text = text;
    _read(text);
    if (_data != null) unawaited(_submit());
  }

  Future<void> _submit() async {
    final data = _data;
    if (data == null || _submitting) return;
    final controller = AppScope.read(context);
    setState(() {
      _submitting = true;
      _failed = false;
    });
    final ok = await controller.login(
      server: data.server,
      school: data.school,
      username: data.username,
      password: '',
      otpSecret: data.secret,
    );
    if (!mounted) return;
    if (ok) {
      Navigator.of(context).pop();
    } else {
      setState(() {
        _submitting = false;
        _failed = true;
      });
    }
  }

  void _onDetect(BarcodeCapture capture) {
    if (_submitting || _data != null) return;
    for (final barcode in capture.barcodes) {
      final raw = barcode.rawValue ?? '';
      if (UntisQrData.parse(raw) != null) {
        _link.text = raw;
        _read(raw);
        Haptics.strong();
        unawaited(_submit());
        return;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.colors;
    final theme = Theme.of(context);
    final controller = AppScope.of(context);
    final data = _data;
    final error = controller.error;

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l10n.qrLoginTitle, style: theme.textTheme.titleLarge),
            const SizedBox(height: 8),
            Text(l10n.qrLoginHint, style: theme.textTheme.bodySmall?.copyWith(color: colors.textSecondary)),
            const SizedBox(height: 16),
            if (widget.camera && data == null) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: AspectRatio(
                  aspectRatio: 1,
                  child: MobileScanner(
                    controller: MobileScannerController(formats: const [BarcodeFormat.qrCode]),
                    onDetect: _onDetect,
                    errorBuilder: (context, _) => ColoredBox(
                      color: colors.surfaceNested,
                      child: Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(l10n.qrLoginNoCamera, textAlign: TextAlign.center),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(l10n.qrLoginScan, textAlign: TextAlign.center, style: theme.textTheme.bodySmall),
              const SizedBox(height: 16),
            ],
            TextField(
              controller: _link,
              minLines: 1,
              maxLines: 3,
              keyboardType: TextInputType.url,
              onChanged: _read,
              onSubmitted: (_) => _submit(),
              decoration: InputDecoration(
                labelText: l10n.qrLoginPaste,
                prefixIcon: const Icon(Icons.qr_code_2_rounded),
                errorText: _invalid ? l10n.qrLoginInvalid : null,
                suffixIcon: IconButton(
                  tooltip: l10n.qrLoginPasteButton,
                  icon: const Icon(Icons.content_paste_rounded),
                  onPressed: _paste,
                ),
              ),
            ),
            if (data != null) ...[
              const SizedBox(height: 12),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.verified_user_outlined, color: colors.signalSuccess),
                title: Text(l10n.qrLoginFound(data.username, data.school)),
                subtitle: Text(data.server),
              ),
            ],
            if (_failed && error != null) ...[
              const SizedBox(height: 8),
              AppErrorBanner(error: error),
            ],
            const SizedBox(height: 16),
            FilledButton(
              onPressed: data == null || _submitting ? null : _submit,
              child: _submitting
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.4))
                  : Text(l10n.qrLoginSubmit),
            ),
          ],
        ),
      ),
    );
  }
}

/// Button for the welcome and login screens.
class QrLoginButton extends StatelessWidget {
  const QrLoginButton({super.key});

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      onPressed: () => showQrLogin(context),
      icon: const Icon(Icons.qr_code_scanner_rounded),
      label: Text(context.l10n.qrLoginButton),
    );
  }
}
