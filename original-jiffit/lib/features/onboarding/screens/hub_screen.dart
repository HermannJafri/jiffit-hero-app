import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/app_language.dart';
import '../../../core/theme.dart';
import '../../../shared/widgets/jiffit_button.dart';
import '../../../shared/widgets/onboarding_scaffold.dart';
import '../providers/onboarding_provider.dart';
import '../../../core/api_error.dart';

class HubScreen extends ConsumerStatefulWidget {
  const HubScreen({super.key});

  @override
  ConsumerState<HubScreen> createState() => _HubScreenState();
}

class _HubScreenState extends ConsumerState<HubScreen> {
  int? _selectedId;
  String? _selectedName;

  @override
  Widget build(BuildContext context) {
    final cityId = ref.watch(onboardingProvider).cityId;
    final cityName = ref.watch(onboardingProvider).cityName ?? 'your city';

    if (cityId == null) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => context.go('/onboarding/city'),
      );
      return const SizedBox();
    }

    final hubsAsync = ref.watch(hubsProvider(cityId));

    return OnboardingScaffold(
      title: 'Select your hub',
      subtitle: context.l10n.t(
        'choose_hub_in_city',
        params: {'city': cityName},
      ),
      step: 5,
      totalSteps: 9,
      body: hubsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(
          child: Text(
            context.l10n.t('failed_to_load_hubs', params: {'error': apiErrorMessage(e)}),
          ),
        ),
        data: (hubs) {
          if (hubs.isEmpty) {
            return Center(
              child: Text(
                context.l10n.text(
                  'No hubs available in this city yet.\nPlease contact Jiffit support.',
                ),
                textAlign: TextAlign.center,
              ),
            );
          }

          // Auto-select if only one hub
          if (hubs.length == 1 && _selectedId == null) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              setState(() {
                _selectedId = hubs[0]['id'] as int;
                _selectedName = hubs[0]['name'] as String;
              });
            });
          }

          return ListView.builder(
            itemCount: hubs.length,
            itemBuilder: (_, i) {
              final id = hubs[i]['id'] as int;
              final name = hubs[i]['name'] as String;
              final isSelected = _selectedId == id;
              return GestureDetector(
                onTap: () => setState(() {
                  _selectedId = id;
                  _selectedName = name;
                }),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  margin: const EdgeInsets.symmetric(vertical: 6),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 14,
                  ),
                  decoration: BoxDecoration(
                    color: isSelected ? context.jf.brand.withAlpha(20) : Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: isSelected ? context.jf.brand : context.jf.divider,
                      width: isSelected ? 2 : 1,
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.store_outlined, size: 20),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          name,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: isSelected
                                ? FontWeight.w600
                                : FontWeight.w400,
                            color: isSelected ? context.jf.brand : context.jf.textPrimary,
                          ),
                        ),
                      ),
                      if (isSelected)
                        Icon(Icons.check_circle, color: context.jf.brand, size: 22),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
      bottom: JiffitButton(
        label: 'Continue',
        onTap: _selectedId == null
            ? null
            : () {
                ref
                    .read(onboardingProvider.notifier)
                    .setHub(_selectedId!, _selectedName!);
                context.push('/onboarding/work-type');
              },
      ),
    );
  }
}
