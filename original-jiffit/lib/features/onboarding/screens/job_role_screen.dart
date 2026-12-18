import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/app_language.dart';
import '../../../core/theme.dart';
import '../../../shared/widgets/jiffit_button.dart';
import '../../../shared/widgets/onboarding_scaffold.dart';
import '../providers/onboarding_provider.dart';
import '../../../core/api_error.dart';

class JobRoleScreen extends ConsumerStatefulWidget {
  const JobRoleScreen({super.key});

  @override
  ConsumerState<JobRoleScreen> createState() => _JobRoleScreenState();
}

class _JobRoleScreenState extends ConsumerState<JobRoleScreen> {
  final Set<int> _selected = {};

  @override
  Widget build(BuildContext context) {
    final rolesAsync = ref.watch(jobRolesProvider);

    return OnboardingScaffold(
      title: 'What\'s your\njob role?',
      subtitle: 'Select all the service types you specialize in',
      step: 3,
      totalSteps: 9,
      body: rolesAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(
          child: Text(
            context.l10n.t('failed_to_load_roles', params: {'error': apiErrorMessage(e)}),
          ),
        ),
        data: (roles) => ListView.builder(
          itemCount: roles.length,
          itemBuilder: (_, i) {
            final id = roles[i]['id'] as int;
            final name = roles[i]['name'] as String;
            final isSelected = _selected.contains(id);
            return GestureDetector(
              onTap: () => setState(() {
                if (isSelected) {
                  _selected.remove(id);
                } else {
                  _selected.add(id);
                }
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
                    Icon(
                      isSelected
                          ? Icons.check_circle
                          : Icons.radio_button_unchecked,
                      color: isSelected ? context.jf.brand : context.jf.divider,
                      size: 22,
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
      bottom: JiffitButton(
        label: 'Continue',
        onTap: _selected.isEmpty
            ? null
            : () {
                ref
                    .read(onboardingProvider.notifier)
                    .setJobRoleIds(_selected.toList());
                context.push('/onboarding/city');
              },
      ),
    );
  }
}
