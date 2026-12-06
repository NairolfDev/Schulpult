import 'package:material_ui/material_ui.dart';
import 'package:units/core/models/untis_models.dart';
import 'package:url_launcher/url_launcher.dart';

/// A WebUntis attachment. Opens its URL, or [fallback] (the WebUntis web app)
/// when the API did not include a direct link.
class AttachmentChip extends StatelessWidget {
  const AttachmentChip({super.key, required this.attachment, this.fallback});

  final UntisAttachment attachment;
  final Uri? fallback;

  @override
  Widget build(BuildContext context) {
    final target = attachment.url.isNotEmpty ? Uri.tryParse(attachment.url) : fallback;
    return ActionChip(
      avatar: const Icon(Icons.attach_file, size: 16),
      label: Text(attachment.name, overflow: TextOverflow.ellipsis),
      onPressed: target == null ? null : () => launchUrl(target, mode: LaunchMode.externalApplication),
    );
  }
}
