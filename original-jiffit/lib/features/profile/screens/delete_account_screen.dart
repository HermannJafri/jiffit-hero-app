import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/api_client.dart';
import '../../../core/api_endpoints.dart';
import '../../../core/theme.dart';
import '../../auth/providers/auth_provider.dart';
import '../../../core/app_language.dart';
import '../../../core/widgets/fill_scroll_view.dart';

class DeleteAccountScreen extends ConsumerStatefulWidget {
  const DeleteAccountScreen({super.key});

  @override
  ConsumerState<DeleteAccountScreen> createState() => _DeleteAccountScreenState();
}

class _DeleteAccountScreenState extends ConsumerState<DeleteAccountScreen> {
  bool _understood = false;
  bool _isDeleting = false;

  /// Closes the account on the server, then clears this device.
  ///
  /// This screen used to wait a second and log out, under a list promising
  /// that everything would be deleted. The list now says what actually
  /// happens, and the call actually happens.
  ///
  /// The local clear runs whatever the server said: a hero who has asked to
  /// leave should not be left looking at their own signed-in session because
  /// the request failed. The failure is reported, and they can try again from
  /// a clean login.
  Future<void> _delete() async {
    setState(() => _isDeleting = true);
    String? error;
    try {
      await dio.delete(APIEndpoints.deleteAccount);
    } catch (_) {
      error = context.l10n.text('Could not close your account. Please try again.');
    }
    if (!mounted) return;
    await ref.read(authProvider.notifier).logout();
    if (!mounted) return;
    context.go('/welcome');
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(error ?? context.l10n.text('Your account has been closed.')),
        backgroundColor: error == null ? null : Colors.red,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.jf.bg,
      appBar: AppBar(
        backgroundColor: context.jf.surface,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_ios_new, size: 20, color: context.jf.textPrimary),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(context.l10n.text('Delete Account'), style: TextStyle(color: context.jf.textPrimary, fontWeight: FontWeight.w700, fontSize: 18)),
        centerTitle: false,
        bottom: PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, color: context.jf.divider),
        ),
      ),
      body: FillScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 24),

            // ── Warning icon ─────────────────────────────────────────────
            Center(
              child: Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  color: context.jf.dangerSoft,
                  shape: BoxShape.circle,
                ),
                child: Icon(Icons.warning_amber_rounded, size: 38, color: context.jf.danger),
              ),
            ),

            const SizedBox(height: 20),

            Center(
              child: Text(context.l10n.text('Are you Sure ?'),
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: context.jf.textPrimary),
              ),
            ),

            const SizedBox(height: 24),

            // ── Consequences box ─────────────────────────────────────────
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: context.jf.dangerSoft,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: context.jf.outline, width: JfBrutal.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(context.l10n.text('This action will:'),
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: context.jf.danger),
                  ),
                  const SizedBox(height: 12),
                  ...[
                    'Sign you out on every device, for good',
                    'Stop job alerts and stop sharing your location',
                    'Free your number, so you can apply again later',
                    'Keep your attendance, payments and documents as '
                        'records the law requires us to hold',
                  ].map((item) => Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Padding(
                              padding: EdgeInsets.only(top: 4),
                              child: Icon(Icons.circle, size: 6, color: context.jf.danger),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(item, style: TextStyle(fontSize: 13, color: context.jf.danger, height: 1.4)),
                            ),
                          ],
                        ),
                      )),
                ],
              ),
            ),

            const SizedBox(height: 20),

            // ── Before you go ────────────────────────────────────────────
            Text(context.l10n.text('Before you go...'), style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: context.jf.textPrimary)),
            const SizedBox(height: 6),
            Text(context.l10n.text("If you're facing any issues, please contact our support team. We're here to help!"),
              style: TextStyle(fontSize: 13, color: context.jf.textSecondary, height: 1.5),
            ),

            const SizedBox(height: 16),

            // ── Understand checkbox ──────────────────────────────────────
            GestureDetector(
              onTap: () => setState(() => _understood = !_understood),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 22,
                    height: 22,
                    child: Checkbox(
                      value: _understood,
                      onChanged: (v) => setState(() => _understood = v!),
                      activeColor: context.jf.danger,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(context.l10n.text('I understand this action is permanent and cannot be undone'),
                      style: TextStyle(fontSize: 13, color: context.jf.textPrimary, height: 1.4),
                    ),
                  ),
                ],
              ),
            ),

            const Spacer(),

            // ── Delete button ────────────────────────────────────────────
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _understood && !_isDeleting ? _delete : null,
                style: ElevatedButton.styleFrom(
                  backgroundColor: context.jf.danger,
                  disabledBackgroundColor: const Color(0xFFE5E7EB),
                  foregroundColor: Colors.white,
                  minimumSize: const Size(double.infinity, 52),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                ),
                child: _isDeleting
                    ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.5))
                    : Text(context.l10n.text('Delete My Account')),
              ),
            ),

            const SizedBox(height: 12),

            SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                onPressed: () => Navigator.of(context).pop(),
                style: OutlinedButton.styleFrom(
                  foregroundColor: context.jf.textPrimary,
                  side: BorderSide(color: context.jf.divider),
                  minimumSize: const Size(double.infinity, 52),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                ),
                child: Text(context.l10n.text('Cancel')),
              ),
            ),

            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }
}
