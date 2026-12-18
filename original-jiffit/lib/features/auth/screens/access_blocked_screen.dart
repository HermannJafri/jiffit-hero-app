import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/theme.dart';
import '../providers/auth_provider.dart';
import '../../../core/app_language.dart';

class AccessBlockedScreen extends ConsumerWidget {
  final String? code;

  const AccessBlockedScreen({super.key, this.code});

  String get _message => switch (code) {
    'HERO_INACTIVE' => 'Your Hero account is inactive. Please contact support.',
    'HERO_BLACKLISTED' =>
      'Your Hero account is blocked. Please contact support.',
    'HERO_SUSPENDED' =>
      'Your Hero account is suspended. Please contact support.',
    _ => 'This Hero account is currently unavailable. Please contact support.',
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.lock_outline_rounded, size: 72, color: context.jf.brand),
              const SizedBox(height: 24),
              Text(context.l10n.text('Account access unavailable'),
                style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 12),
              Text(_message, textAlign: TextAlign.center),
              const SizedBox(height: 32),
              ElevatedButton(
                onPressed: () async {
                  await ref.read(authProvider.notifier).logout();
                  if (context.mounted) context.go('/welcome');
                },
                child: Text(context.l10n.text('Return to login')),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
