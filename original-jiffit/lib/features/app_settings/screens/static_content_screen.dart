import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/theme.dart';
import '../app_settings_provider.dart';
import '../../../core/app_language.dart';

enum StaticContentKey { termsAndConditions, privacyPolicy, aboutUs }

class StaticContentScreen extends ConsumerStatefulWidget {
  final String title;
  final StaticContentKey contentKey;
  const StaticContentScreen({ super.key, required this.title, required this.contentKey });

  @override
  ConsumerState<StaticContentScreen> createState() => _StaticContentScreenState();
}

class _StaticContentScreenState extends ConsumerState<StaticContentScreen> {
  bool _isRefreshing = false;

  @override
  void initState() {
    super.initState();
    // Force a fresh fetch every time the user opens this screen — so dashboard
    // edits are visible without restarting the app.
    WidgetsBinding.instance.addPostFrameCallback((_) => _doRefresh());
  }

  Future<void> _doRefresh() async {
    if (!mounted) return;
    setState(() => _isRefreshing = true);
    await ref.read(appSettingsProvider.notifier).refresh();
    if (mounted) setState(() => _isRefreshing = false);
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(appSettingsProvider);
    final body = switch (widget.contentKey) {
      StaticContentKey.termsAndConditions => settings.content.termsAndConditions,
      StaticContentKey.privacyPolicy      => settings.content.privacyPolicy,
      StaticContentKey.aboutUs            => settings.content.aboutUs,
    };

    return Scaffold(
      backgroundColor: context.jf.bg,
      appBar: AppBar(
        backgroundColor: context.jf.surface,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_ios_new, size: 20, color: context.jf.textPrimary),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(context.l10n.text(widget.title), style: TextStyle(color: context.jf.textPrimary, fontWeight: FontWeight.w700, fontSize: 18)),
        centerTitle: false,
        bottom: PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, color: context.jf.divider),
        ),
        actions: [
          IconButton(
            icon: _isRefreshing
                ? SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: context.jf.brand))
                : Icon(Icons.refresh, color: context.jf.textSecondary, size: 20),
            tooltip: context.l10n.text('Refresh'),
            onPressed: _isRefreshing ? null : _doRefresh,
          ),
        ],
      ),
      body: RefreshIndicator(
        color: context.jf.brand,
        onRefresh: _doRefresh,
        child: body.trim().isEmpty
            ? ListView(
                children: [
                  SizedBox(height: 100),
                  Padding(
                    padding: EdgeInsets.all(24),
                    child: Text(context.l10n.text('This content has not been published yet. Please check back later.'),
                      style: TextStyle(color: context.jf.textSecondary, fontSize: 14),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ],
              )
            : SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(20),
                child: SelectableText(
                  body,
                  style: TextStyle(
                    fontSize: 14,
                    height: 1.6,
                    color: context.jf.textPrimary,
                  ),
                ),
              ),
      ),
    );
  }
}
