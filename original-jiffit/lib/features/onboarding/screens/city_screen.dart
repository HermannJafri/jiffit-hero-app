import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/app_language.dart';
import '../../../core/theme.dart';
import '../../../shared/widgets/jiffit_button.dart';
import '../../../shared/widgets/onboarding_scaffold.dart';
import '../providers/onboarding_provider.dart';
import '../../../core/api_error.dart';

class CityScreen extends ConsumerStatefulWidget {
  const CityScreen({super.key});

  @override
  ConsumerState<CityScreen> createState() => _CityScreenState();
}

class _CityScreenState extends ConsumerState<CityScreen> {
  int? _selectedId;
  String? _selectedName;
  String _search = '';

  @override
  Widget build(BuildContext context) {
    final cities = ref.watch(citiesProvider);

    return OnboardingScaffold(
      title: 'Select your\ncity',
      subtitle: 'Choose the city where you\'ll be working',
      step: 4,
      totalSteps: 9,
      body: cities.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(
          child: Text(
            context.l10n.t('failed_to_load_cities', params: {'error': apiErrorMessage(e)}),
          ),
        ),
        data: (list) {
          final filtered = list
              .where(
                (c) => (c['name'] as String).toLowerCase().contains(
                  _search.toLowerCase(),
                ),
              )
              .toList();
          return Column(
            children: [
              TextField(
                decoration: InputDecoration(
                  hintText: context.l10n.text('Search city...'),
                  prefixIcon: Icon(Icons.search),
                ),
                onChanged: (v) => setState(() => _search = v),
              ),
              const SizedBox(height: 12),
              Expanded(
                child: ListView.builder(
                  itemCount: filtered.length,
                  itemBuilder: (_, i) {
                    final city = filtered[i];
                    final id = city['id'] as int;
                    final name = city['name'] as String;
                    final isSelected = _selectedId == id;
                    return GestureDetector(
                      onTap: () => setState(() {
                        _selectedId = id;
                        _selectedName = name;
                      }),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        margin: const EdgeInsets.symmetric(vertical: 5),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 14,
                        ),
                        decoration: BoxDecoration(
                          color: isSelected
                              ? context.jf.brand.withAlpha(20)
                              : Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: isSelected ? context.jf.brand : context.jf.divider,
                            width: isSelected ? 2 : 1,
                          ),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.location_on_outlined, size: 20),
                            const SizedBox(width: 10),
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
                              Icon(
                                Icons.check_circle,
                                color: context.jf.brand,
                                size: 20,
                              ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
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
                    .setCity(_selectedId!, _selectedName!);
                context.push('/onboarding/hub');
              },
      ),
    );
  }
}
