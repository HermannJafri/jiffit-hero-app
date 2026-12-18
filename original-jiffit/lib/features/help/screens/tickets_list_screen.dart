import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../../core/theme.dart';
import '../../../core/socket_service.dart';
import '../providers/support_chat_provider.dart';
import '../../../core/app_language.dart';

class TicketsListScreen extends ConsumerStatefulWidget {
  const TicketsListScreen({super.key});

  @override
  ConsumerState<TicketsListScreen> createState() => _TicketsListScreenState();
}

class _TicketsListScreenState extends ConsumerState<TicketsListScreen> {
  void Function(dynamic)? _socketHandler;

  @override
  void initState() {
    super.initState();
    // Live refresh whenever something changes
    _socketHandler = (_) {
      if (mounted) ref.invalidate(ticketsProvider);
    };
    socketService.on('support:thread:updated', _socketHandler!);
    socketService.on('support:message:new', _socketHandler!);
  }

  @override
  void dispose() {
    socketService.off('support:thread:updated');
    socketService.off('support:message:new');
    super.dispose();
  }

  Future<void> _newTicket() async {
    final result = await showModalBottomSheet<_NewTicketData>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => const _NewTicketSheet(),
    );
    if (result == null || !mounted) return;

    final ticket = await ref.read(supportChatProvider.notifier).createTicket(
          subject: result.subject,
          firstMessage: result.message,
        );
    if (ticket == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.l10n.text('Could not create ticket. Please try again.'))),
        );
      }
      return;
    }
    if (mounted) {
      ref.invalidate(ticketsProvider);
      context.push('/profile/help/chat/${ticket.id}');
    }
  }

  @override
  Widget build(BuildContext context) {
    final ticketsAsync = ref.watch(ticketsProvider);

    return Scaffold(
      backgroundColor: context.jf.bg,
      appBar: AppBar(
        backgroundColor: context.jf.surface,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_ios_new, size: 20, color: context.jf.textPrimary),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(context.l10n.text('Support Tickets'),
            style: TextStyle(color: context.jf.textPrimary, fontWeight: FontWeight.w700, fontSize: 18)),
        centerTitle: false,
        bottom: PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, color: context.jf.divider),
        ),
      ),
      body: RefreshIndicator(
        color: context.jf.brand,
        onRefresh: () async {
          ref.invalidate(ticketsProvider);
          await ref.read(ticketsProvider.future);
        },
        child: ticketsAsync.when(
          loading: () => Center(child: CircularProgressIndicator(color: context.jf.brand)),
          error: (_, __) => Center(child: Text(context.l10n.text('Failed to load tickets'),
              style: TextStyle(color: context.jf.textSecondary))),
          data: (tickets) {
            final open = tickets.where((t) => t.isOpen).toList();
            final closed = tickets.where((t) => !t.isOpen).toList();

            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
              physics: const AlwaysScrollableScrollPhysics(),
              children: [
                if (tickets.isEmpty) ...[
                  const SizedBox(height: 40),
                  Center(
                    child: Column(
                      children: [
                        Container(
                          width: 90, height: 90,
                          decoration: BoxDecoration(
                              color: context.jf.brand.withAlpha(20), shape: BoxShape.circle),
                          child: Icon(Icons.chat_bubble_outline, size: 42, color: context.jf.brand),
                        ),
                        const SizedBox(height: 16),
                        Text(context.l10n.text('No tickets yet'),
                            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: context.jf.textPrimary)),
                        const SizedBox(height: 6),
                        Padding(
                          padding: EdgeInsets.symmetric(horizontal: 40),
                          child: Text(context.l10n.text('Have a question or need help? Tap the button below to start a new conversation with our support team.'),
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 13, color: context.jf.textSecondary, height: 1.5),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],

                if (open.isNotEmpty) ...[
                  _SectionTitle(label: 'Active', color: context.jf.success),
                  const SizedBox(height: 8),
                  ...open.map((t) => _TicketCard(ticket: t)),
                  const SizedBox(height: 18),
                ],

                if (closed.isNotEmpty) ...[
                  _SectionTitle(label: 'Resolved', color: context.jf.textSecondary),
                  const SizedBox(height: 8),
                  ...closed.map((t) => _TicketCard(ticket: t)),
                ],
              ],
            );
          },
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: context.jf.brandFill,
        foregroundColor: Colors.white,
        onPressed: _newTicket,
        icon: const Icon(Icons.add),
        label: Text(context.l10n.text('New Ticket'), style: TextStyle(fontWeight: FontWeight.w600)),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String label;
  final Color color;
  const _SectionTitle({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Row(children: [
      Container(width: 6, height: 6, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
      const SizedBox(width: 8),
      Text(context.l10n.text(label).toUpperCase(),
          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: color, letterSpacing: 0.6)),
    ]);
  }
}

class _TicketCard extends StatelessWidget {
  final SupportTicket ticket;
  const _TicketCard({required this.ticket});

  @override
  Widget build(BuildContext context) {
    final isOpen = ticket.isOpen;
    final fmtDate = DateFormat('MMM d, h:mm a').format(ticket.lastMessageAt);

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: context.jf.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: ticket.unreadByHero > 0 ? context.jf.brand.withAlpha(80) : context.jf.divider),
      ),
      child: InkWell(
        onTap: () => context.push('/profile/help/chat/${ticket.id}'),
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: context.jf.brand.withAlpha(20),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(ticket.ticketNo,
                        style: TextStyle(
                            fontSize: 11, color: context.jf.brand, fontWeight: FontWeight.w700, letterSpacing: 0.5)),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: isOpen ? context.jf.successSoft : context.jf.surfaceAlt,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(
                        isOpen ? Icons.circle : Icons.check_circle,
                        size: 10,
                        color: isOpen ? context.jf.success : context.jf.textSecondary,
                      ),
                      const SizedBox(width: 4),
                      Text(context.l10n.text(isOpen ? 'Active' : 'Resolved'),
                        style: TextStyle(
                          fontSize: 11,
                          color: isOpen ? context.jf.success : context.jf.textSecondary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ]),
                  ),
                  const Spacer(),
                  if (ticket.unreadByHero > 0)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(color: context.jf.brandFill, borderRadius: BorderRadius.circular(20)),
                      child: Text('${ticket.unreadByHero} new',
                          style: const TextStyle(
                              fontSize: 11, color: Colors.white, fontWeight: FontWeight.w700)),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              Text(context.l10n.text(ticket.subject?.isNotEmpty == true ? ticket.subject! : 'Support conversation'),
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: context.jf.textPrimary),
                maxLines: 1, overflow: TextOverflow.ellipsis,
              ),
              if (ticket.lastMessage != null) ...[
                const SizedBox(height: 4),
                Text(
                  ticket.lastMessage!,
                  style: TextStyle(fontSize: 13, color: context.jf.textSecondary, height: 1.4),
                  maxLines: 2, overflow: TextOverflow.ellipsis,
                ),
              ],
              const SizedBox(height: 8),
              Row(children: [
                Icon(Icons.access_time, size: 12, color: context.jf.textSecondary),
                const SizedBox(width: 4),
                Text(fmtDate, style: TextStyle(fontSize: 11, color: context.jf.textSecondary)),
                const Spacer(),
                Icon(Icons.chevron_right, size: 18, color: context.jf.textSecondary),
              ]),
            ],
          ),
        ),
      ),
    );
  }
}

// ── New ticket bottom sheet ──────────────────────────────────────────────────

class _NewTicketData {
  final String? subject;
  final String message;
  _NewTicketData({this.subject, required this.message});
}

class _NewTicketSheet extends StatefulWidget {
  const _NewTicketSheet();

  @override
  State<_NewTicketSheet> createState() => _NewTicketSheetState();
}

class _NewTicketSheetState extends State<_NewTicketSheet> {
  final _subjectCtrl = TextEditingController();
  final _messageCtrl = TextEditingController();
  bool _sending = false;

  @override
  void dispose() {
    _subjectCtrl.dispose();
    _messageCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    final msg = _messageCtrl.text.trim();
    if (msg.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.text('Please describe your issue'))),
      );
      return;
    }
    setState(() => _sending = true);
    Navigator.of(context).pop(_NewTicketData(
      subject: _subjectCtrl.text.trim().isEmpty ? null : _subjectCtrl.text.trim(),
      message: msg,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: Container(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40, height: 4,
                margin: const EdgeInsets.only(bottom: 14),
                decoration: BoxDecoration(color: context.jf.divider, borderRadius: BorderRadius.circular(2)),
              ),
            ),
            Text(context.l10n.text('Start a new ticket'),
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: context.jf.textPrimary)),
            const SizedBox(height: 6),
            Text(context.l10n.text('Tell us what you need help with — our support team will respond shortly.'),
                style: TextStyle(fontSize: 12, color: context.jf.textSecondary, height: 1.4)),
            const SizedBox(height: 16),
            TextField(
              controller: _subjectCtrl,
              decoration: InputDecoration(
                labelText: context.l10n.text('Subject (optional)'),
                hintText: context.l10n.text('e.g. "Booking issue" or "Payment problem"'),
                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: context.jf.divider)),
                enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: context.jf.divider)),
                focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: context.jf.brand)),
              ),
              maxLength: 100,
            ),
            const SizedBox(height: 4),
            TextField(
              controller: _messageCtrl,
              maxLines: 4,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: context.l10n.text('How can we help? *'),
                hintText: context.l10n.text('Describe your issue...'),
                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: context.jf.divider)),
                enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: context.jf.divider)),
                focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: context.jf.brand)),
              ),
              maxLength: 500,
            ),
            const SizedBox(height: 12),
            ElevatedButton(
              onPressed: _sending ? null : _submit,
              style: ElevatedButton.styleFrom(
                backgroundColor: context.jf.brandFill,
                foregroundColor: Colors.white,
                minimumSize: const Size.fromHeight(48),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: _sending
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : Text(context.l10n.text('Start Chat'), style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
            ),
          ],
        ),
      ),
    );
  }
}
