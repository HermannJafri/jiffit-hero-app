import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../../core/theme.dart';
import '../providers/leave_provider.dart';
import '../../../core/app_language.dart';
import '../../../core/api_error.dart';

class WeekendLeaveRequestScreen extends ConsumerStatefulWidget {
  const WeekendLeaveRequestScreen({super.key});

  @override
  ConsumerState<WeekendLeaveRequestScreen> createState() => _WeekendLeaveRequestScreenState();
}

class _WeekendLeaveRequestScreenState extends ConsumerState<WeekendLeaveRequestScreen> {
  DateTime? _date;
  final _reasonCtrl = TextEditingController();
  bool _submitting = false;

  @override
  void dispose() {
    _reasonCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _nextWeekend(),
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 365)),
      // Only Saturday or Sunday dates are selectable — everything else is
      // greyed out, since this endpoint exists specifically for weekend leave.
      selectableDayPredicate: (d) =>
          d.weekday == DateTime.saturday || d.weekday == DateTime.sunday,
    );
    if (picked != null) setState(() => _date = picked);
  }

  DateTime _nextWeekend() {
    var d = DateTime.now();
    while (d.weekday != DateTime.saturday && d.weekday != DateTime.sunday) {
      d = d.add(const Duration(days: 1));
    }
    return d;
  }

  Future<void> _submit() async {
    if (_date == null) {
      _err('Please select a Saturday or Sunday date');
      return;
    }
    if (_reasonCtrl.text.trim().length < 10) {
      _err('Reason must be at least 10 characters');
      return;
    }
    setState(() => _submitting = true);
    try {
      await ref.read(leaveProvider.notifier).applyWeekend(
            date: DateFormat('yyyy-MM-dd').format(_date!),
            reason: _reasonCtrl.text.trim(),
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(context.l10n.text('Your request has been submitted. The admin will review it and notify you.'),
          ),
          backgroundColor: Colors.green,
        ),
      );
      context.pop();
    } on DioException catch (e) {
      _err(_dioMessage(e));
    } catch (e) {
      _err(apiErrorMessage(e));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  // Never e.message: for a dropped connection that is the HTTP client's own
  // text, server address and all (core/api_error.dart).
  String _dioMessage(DioException e) => apiErrorMessage(e);

  void _err(String msg) => ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(msg), backgroundColor: Colors.red),
      );

  @override
  Widget build(BuildContext context) {
    final fmt = DateFormat('EEEE, d MMM yyyy');
    return Scaffold(
      backgroundColor: context.jf.bg,
      appBar: AppBar(
        backgroundColor: context.jf.surface,
        foregroundColor: context.jf.textPrimary,
        elevation: 0,
        title: Text(context.l10n.text('Request Weekend Leave'), style: TextStyle(fontWeight: FontWeight.bold)),
        leading: IconButton(icon: const Icon(Icons.arrow_back), onPressed: () => context.pop()),
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: context.jf.brandSoft, borderRadius: BorderRadius.circular(12)),
            child: Text(
              context.l10n.text(
                'This is for taking a Saturday or Sunday off. Weekend leave is reviewed by the admin and may carry a penalty if approved.',
              ),
              style: TextStyle(fontSize: 13, color: context.jf.textSecondary),
            ),
          ),
          const SizedBox(height: 20),
          Text(context.l10n.text('Date (Saturday or Sunday only) *'), style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          InkWell(
            onTap: _pickDate,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
              decoration: BoxDecoration(color: context.jf.surface, borderRadius: BorderRadius.circular(10)),
              child: Row(children: [
                Icon(Icons.calendar_today, color: context.jf.textSecondary, size: 18),
                const SizedBox(width: 12),
                Expanded(child: Text(context.l10n.text(_date == null ? 'Select a weekend date' : fmt.format(_date!)),
                  style: TextStyle(color: context.jf.textSecondary),
                )),
              ]),
            ),
          ),
          const SizedBox(height: 20),
          Text(context.l10n.text('Reason for Leave *'), style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
          const SizedBox(height: 10),
          TextField(
            controller: _reasonCtrl,
            minLines: 5,
            maxLines: 7,
            decoration: InputDecoration(hintText: context.l10n.text('Describe the reason (min 10 characters)')),
          ),
          const SizedBox(height: 24),
          ElevatedButton(
            onPressed: _submitting ? null : _submit,
            child: _submitting
                ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                : Text(context.l10n.text('Submit Request')),
          ),
        ],
      ),
    );
  }
}
