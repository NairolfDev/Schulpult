import 'package:flutter/foundation.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:units/core/models/untis_models.dart';
import 'package:units/core/theme/app_theme.dart';
import 'package:units/core/widgets/common.dart';
import 'package:units/core/widgets/units_logo.dart';
import 'package:units/features/auth/qr_login_sheet.dart';
import 'package:units/l10n/l10n.dart';
import 'package:units/state/app_controller.dart';
import 'package:units/state/app_scope.dart';

/// Login for a new profile (after the school search) or re-login of the
/// active profile.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, this.manual = false});

  /// Show server and school fields instead of a picked school.
  final bool manual;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _server = TextEditingController();
  final _school = TextEditingController();
  final _username = TextEditingController();
  final _password = TextEditingController();
  final _proxy = TextEditingController();
  final _passwordFocus = FocusNode();
  bool _obscure = true;
  bool _advanced = false;
  bool _submitting = false;
  bool _prefilled = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_prefilled) return;
    _prefilled = true;
    final controller = AppScope.read(context);
    final draft = controller.draftSchool;
    final active = controller.activeProfile;
    if (draft != null) {
      _server.text = draft.server;
      _school.text = draft.loginName;
    } else if (_isReauth(controller) && active != null) {
      _server.text = active.server;
      _school.text = active.schoolLoginName;
      _username.text = active.username;
    }
    _proxy.text = controller.settings.corsProxyUrl;
    _advanced = widget.manual || (draft == null && !_isReauth(controller));
  }

  bool _isReauth(AppController controller) =>
      controller.phase == AppPhase.needsLogin &&
      controller.activeProfile != null &&
      !controller.isAddingProfile;

  @override
  void dispose() {
    _server.dispose();
    _school.dispose();
    _username.dispose();
    _password.dispose();
    _proxy.dispose();
    _passwordFocus.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final controller = AppScope.read(context);
    final draft = controller.draftSchool;
    final active = controller.activeProfile;
    setState(() => _submitting = true);
    await controller.login(
      server: _server.text,
      school: _school.text,
      username: _username.text,
      password: _password.text,
      schoolDisplayName: draft?.displayName ??
          (_isReauth(controller) ? active?.schoolDisplayName ?? '' : ''),
      schoolAddress:
          draft?.address ?? (_isReauth(controller) ? active?.schoolAddress ?? '' : ''),
      corsProxyUrl: _proxy.text,
    );
    if (mounted) setState(() => _submitting = false);
  }

  void _back(AppController controller) {
    if (_isReauth(controller)) {
      controller.showProfilePicker();
      return;
    }
    context.go('/school');
  }

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context);
    final l10n = context.l10n;
    final colors = context.colors;
    final theme = Theme.of(context);
    final draft = controller.draftSchool;
    final reauth = _isReauth(controller);
    final active = controller.activeProfile;
    final error = controller.error;

    String? required(String? v) =>
        (v == null || v.trim().isEmpty) ? l10n.loginRequired : null;

    final schoolCard = draft != null || reauth
        ? SectionCard(
            padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
            child: Row(
              children: [
                if (reauth && active != null)
                  ProfileAvatar(profile: active, size: 40)
                else
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: colors.accent.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(Icons.school, color: colors.accent),
                  ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        draft?.displayName ?? active?.schoolLabel ?? '',
                        style: theme.textTheme.titleSmall,
                      ),
                      Text(
                        draft?.address.isNotEmpty == true
                            ? draft!.address
                            : (draft?.server ?? active?.server ?? ''),
                        style: theme.textTheme.bodySmall,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                if (!reauth)
                  TextButton(
                    onPressed: () => context.go('/school'),
                    child: Text(l10n.loginChangeSchool),
                  ),
              ],
            ),
          )
        : null;

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: l10n.commonBack,
          icon: const Icon(Icons.arrow_back),
          onPressed: () => _back(controller),
        ),
        actions: [
          if (reauth && controller.profiles.length > 1)
            TextButton(
              onPressed: controller.showProfilePicker,
              child: Text(l10n.loginOtherProfile),
            ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: AutofillGroup(
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Center(child: UnitsLogo(size: 64)),
                      const SizedBox(height: 16),
                      Text(
                        reauth ? l10n.loginReauthTitle : l10n.loginTitle,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.headlineMedium,
                      ),
                      if (reauth) ...[
                        const SizedBox(height: 6),
                        Text(
                          l10n.loginReauthHint,
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodySmall,
                        ),
                      ],
                      const SizedBox(height: 20),
                      ?schoolCard,
                      if (schoolCard != null) const SizedBox(height: 16),
                      if (error != null && !_submitting) ...[
                        AppErrorBanner(error: error),
                        const SizedBox(height: 12),
                      ],
                      TextFormField(
                        controller: _username,
                        enabled: !reauth,
                        autofillHints: const [AutofillHints.username],
                        textInputAction: TextInputAction.next,
                        validator: required,
                        onFieldSubmitted: (_) => _passwordFocus.requestFocus(),
                        decoration: InputDecoration(
                          labelText: l10n.loginUsername,
                          prefixIcon: const Icon(Icons.person_outline),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _password,
                        focusNode: _passwordFocus,
                        autofocus: reauth,
                        obscureText: _obscure,
                        autofillHints: const [AutofillHints.password],
                        textInputAction: TextInputAction.done,
                        validator: (v) => (v == null || v.isEmpty) ? l10n.loginRequired : null,
                        onFieldSubmitted: (_) => _submit(),
                        decoration: InputDecoration(
                          labelText: l10n.loginPassword,
                          prefixIcon: const Icon(Icons.lock_outline),
                          suffixIcon: IconButton(
                            tooltip: _obscure ? l10n.loginShowPassword : l10n.loginHidePassword,
                            icon: Icon(_obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                            onPressed: () => setState(() => _obscure = !_obscure),
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      if (!reauth)
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton.icon(
                            onPressed: () => setState(() => _advanced = !_advanced),
                            icon: Icon(_advanced ? Icons.expand_less : Icons.expand_more),
                            label: Text(l10n.loginAdvanced),
                          ),
                        ),
                      AnimatedSize(
                        duration: const Duration(milliseconds: 180),
                        child: _advanced && !reauth
                            ? Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  TextFormField(
                                    controller: _server,
                                    validator: required,
                                    keyboardType: TextInputType.url,
                                    decoration: InputDecoration(
                                      labelText: l10n.loginServer,
                                      hintText: l10n.loginServerHint,
                                      prefixIcon: const Icon(Icons.dns_outlined),
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  TextFormField(
                                    controller: _school,
                                    validator: required,
                                    decoration: InputDecoration(
                                      labelText: l10n.loginSchoolName,
                                      prefixIcon: const Icon(Icons.school_outlined),
                                    ),
                                  ),
                                  if (kIsWeb) ...[
                                    const SizedBox(height: 12),
                                    TextFormField(
                                      controller: _proxy,
                                      keyboardType: TextInputType.url,
                                      decoration: InputDecoration(
                                        labelText: l10n.loginProxy,
                                        helperText: l10n.loginProxyHint,
                                        prefixIcon: const Icon(Icons.shield_outlined),
                                      ),
                                    ),
                                  ],
                                  const SizedBox(height: 8),
                                ],
                              )
                            : const SizedBox(width: double.infinity),
                      ),
                      if (kIsWeb && _proxy.text.trim().isEmpty) ...[
                        Text(
                          l10n.loginWebHint,
                          style: theme.textTheme.bodySmall?.copyWith(color: colors.signalChange),
                        ),
                        const SizedBox(height: 8),
                      ],
                      const SizedBox(height: 8),
                      FilledButton(
                        onPressed: _submitting ? null : _submit,
                        child: _submitting
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(strokeWidth: 2.4),
                              )
                            : Text(l10n.loginSubmit),
                      ),
                      const SizedBox(height: 10),
                      const QrLoginButton(),
                      if (reauth && active != null) ...[
                        const SizedBox(height: 12),
                        TextButton(
                          onPressed: () => _confirmRemove(context, controller, active),
                          style: TextButton.styleFrom(foregroundColor: colors.signalDanger),
                          child: Text(l10n.loginRemoveProfile),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

Future<void> _confirmRemove(
  BuildContext context,
  AppController controller,
  SchoolProfile profile,
) async {
  final ok = await confirmRemoveProfile(context, profile);
  if (ok) await controller.removeProfile(profile.id);
}

/// Asks before deleting a profile and its data.
Future<bool> confirmRemoveProfile(BuildContext context, SchoolProfile profile) async {
  final l10n = context.l10n;
  final result = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      icon: Icon(Icons.delete_outline, color: context.colors.signalDanger),
      title: Text(l10n.loginRemoveProfile),
      content: Text(l10n.profilesRemoveConfirm(profile.schoolLabel)),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(l10n.commonCancel),
        ),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: context.colors.signalDanger),
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(l10n.commonDelete),
        ),
      ],
    ),
  );
  return result ?? false;
}
