import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../../core/api_client.dart';
import '../../../core/api_endpoints.dart';
import '../../../core/theme.dart';
import '../../../core/app_language.dart';
import '../../../core/api_error.dart';

class Holiday {
  final int id;
  final String date;
  final String name;
  final String type; // NATIONAL / REGIONAL / COMPANY / OPTIONAL
  final String? stateName;

  const Holiday({
    required this.id,
    required this.date,
    required this.name,
    required this.type,
    this.stateName,
  });

  factory Holiday.fromJson(Map<String, dynamic> j) => Holiday(
        id:        j['id'] as int,
        date:      j['date'] as String,
        name:      j['name'] as String,
        type:      j['type'] as String,
        stateName: (j['state'] as Map<String, dynamic>?)?['name'] as String?,
      );
}

final holidaysProvider = FutureProvider.family<List<Holiday>, int>((ref, year) async {
  final res = await dio.get(APIEndpoints.holidaysHero, queryParameters: {'year': year});
  final list = (res.data['data'] as List)
      .map((e) => Holiday.fromJson(e as Map<String, dynamic>))
      .toList();
  return list;
});

class HolidaysScreen extends ConsumerStatefulWidget {
  const HolidaysScreen({super.key});

  @override
  ConsumerState<HolidaysScreen> createState() => _HolidaysScreenState();
}

class _HolidaysScreenState extends ConsumerState<HolidaysScreen> {
  int _year = DateTime.now().year;

  Color _typeColor(String type) {
    switch (type) {
      case 'NATIONAL': return Colors.red.shade600;
      case 'REGIONAL': return Colors.blue.shade600;
      case 'COMPANY':  return context.jf.brand;
      case 'OPTIONAL': return Colors.grey.shade600;
      default:         return Colors.grey.shade500;
    }
  }

  @override
  Widget build(BuildContext context) {
    final asyncHolidays = ref.watch(holidaysProvider(_year));

    return Scaffold(
      backgroundColor: context.jf.bg,
      appBar: AppBar(
        title: Text(context.l10n.text('Holiday Calendar'), style: TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: context.jf.surface,
        foregroundColor: context.jf.textPrimary,
        elevation: 0,
        leading: IconButton(icon: const Icon(Icons.arrow_back), onPressed: () => context.pop()),
      ),
      body: Column(
        children: [
          // Year selector
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                IconButton(
                  onPressed: () => setState(() => _year--),
                  icon: const Icon(Icons.chevron_left),
                ),
                Expanded(
                  child: Center(
                    child: Text(
                      '$_year',
                      style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: context.jf.textPrimary),
                    ),
                  ),
                ),
                IconButton(
                  onPressed: () => setState(() => _year++),
                  icon: const Icon(Icons.chevron_right),
                ),
              ],
            ),
          ),

          Expanded(
            child: asyncHolidays.when(
              loading: () => Center(child: CircularProgressIndicator(color: context.jf.brand)),
              error: (e, _) => Center(child: Text(apiErrorMessage(e), style: TextStyle(color: context.jf.textSecondary))),
              data: (holidays) {
                if (holidays.isEmpty) {
                  return Center(
                    child: Text(context.l10n.text('No holidays added for this year'), style: TextStyle(color: context.jf.textSecondary)),
                  );
                }
                return RefreshIndicator(
                  color: context.jf.brand,
                  onRefresh: () async => ref.invalidate(holidaysProvider(_year)),
                  child: ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    itemCount: holidays.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (_, i) {
                      final h = holidays[i];
                      DateTime? d;
                      try { d = DateTime.parse(h.date); } catch (_) {}
                      final dayLabel = d != null ? DateFormat('d').format(d) : '—';
                      final monthLabel = d != null ? DateFormat('MMM').format(d).toUpperCase() : '';
                      final weekdayLabel = d != null ? DateFormat('EEEE').format(d) : '';

                      return Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: context.jf.surface,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: context.jf.divider),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 60,
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              decoration: BoxDecoration(
                                color: _typeColor(h.type).withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Column(
                                children: [
                                  Text(dayLabel,
                                      style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: _typeColor(h.type), height: 1)),
                                  const SizedBox(height: 2),
                                  Text(monthLabel,
                                      style: TextStyle(fontSize: 11, color: _typeColor(h.type), letterSpacing: 1)),
                                ],
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(h.name,
                                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: context.jf.textPrimary)),
                                  const SizedBox(height: 4),
                                  Row(
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                        decoration: BoxDecoration(
                                          color: _typeColor(h.type).withValues(alpha: 0.12),
                                          borderRadius: BorderRadius.circular(6),
                                        ),
                                        child: Text(h.type,
                                            style: TextStyle(fontSize: 10, color: _typeColor(h.type), fontWeight: FontWeight.w700, letterSpacing: 0.5)),
                                      ),
                                      const SizedBox(width: 8),
                                      Flexible(
                                        child: Text(
                                          [weekdayLabel, if (h.stateName != null) h.stateName!].where((s) => s.isNotEmpty).join(' · '),
                                          style: TextStyle(fontSize: 11, color: context.jf.textSecondary),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
