import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../core/theme.dart';
import '../../../core/socket_service.dart';
import '../providers/support_chat_provider.dart';
import '../../../core/app_language.dart';

class SupportChatScreen extends ConsumerStatefulWidget {
  final int ticketId;
  const SupportChatScreen({super.key, required this.ticketId});

  @override
  ConsumerState<SupportChatScreen> createState() => _SupportChatScreenState();
}

class _SupportChatScreenState extends ConsumerState<SupportChatScreen> {
  final _ctrl = TextEditingController();
  final _scrollCtrl = ScrollController();
  void Function(dynamic)? _msgHandler;
  void Function(dynamic)? _typingHandler;
  void Function(dynamic)? _threadHandler;

  Timer? _typingStopTimer;
  Timer? _typingResetTimer;
  DateTime _lastTypingEmit = DateTime.fromMillisecondsSinceEpoch(0);
  bool _isCurrentlyTyping = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      ref.read(supportChatProvider.notifier).clear();
      await ref.read(supportChatProvider.notifier).load(widget.ticketId);
      _scrollToBottom();
    });

    // Incoming admin messages
    _msgHandler = (data) {
      try {
        final json = data is Map ? Map<String, dynamic>.from(data) : null;
        if (json == null) return;
        if ((json['threadId'] as num?)?.toInt() != widget.ticketId) return;
        final msg = json['message'];
        if (msg is Map) {
          ref.read(supportChatProvider.notifier)
              .onIncomingMessage(Map<String, dynamic>.from(msg));
        }
      } catch (_) {}
    };
    socketService.on('support:message:new', _msgHandler!);

    // Typing indicator from admin
    _typingHandler = (data) {
      try {
        final json = data is Map ? Map<String, dynamic>.from(data) : null;
        if (json == null) return;
        if ((json['threadId'] as num?)?.toInt() != widget.ticketId) return;
        if (json['senderType'] != 'ADMIN') return;
        final isTyping = json['isTyping'] == true;
        ref.read(supportChatProvider.notifier).setAdminTyping(isTyping);
        // Safety: hide after 5s of no further events
        _typingResetTimer?.cancel();
        if (isTyping) {
          _typingResetTimer = Timer(const Duration(seconds: 5), () {
            if (mounted) ref.read(supportChatProvider.notifier).setAdminTyping(false);
          });
        }
      } catch (_) {}
    };
    socketService.on('support:typing', _typingHandler!);

    // Ticket status change (e.g. admin closes it)
    _threadHandler = (_) {
      // Reload ticket to refresh status
      if (mounted) ref.read(supportChatProvider.notifier).load(widget.ticketId);
    };
    socketService.on('support:thread:updated', _threadHandler!);
  }

  @override
  void dispose() {
    _typingStopTimer?.cancel();
    _typingResetTimer?.cancel();
    // Notify admin we stopped typing if we were
    if (_isCurrentlyTyping) {
      _emitTyping(false);
    }
    socketService.off('support:message:new');
    socketService.off('support:typing');
    socketService.off('support:thread:updated');
    _ctrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    if (_scrollCtrl.hasClients) {
      _scrollCtrl.animateTo(
        _scrollCtrl.position.maxScrollExtent,
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
      );
    }
  }

  void _emitTyping(bool typing) {
    if (_isCurrentlyTyping == typing) return;
    _isCurrentlyTyping = typing;
    socketService.socket.emit('support:typing', {
      'threadId': widget.ticketId,
      'isTyping': typing,
    });
  }

  void _onTextChanged(String _) {
    // Throttle "typing: true" emissions (every ~2s)
    final now = DateTime.now();
    if (now.difference(_lastTypingEmit).inMilliseconds > 2000) {
      _lastTypingEmit = now;
      _emitTyping(true);
    }
    // Debounce: stop after 2s of no typing
    _typingStopTimer?.cancel();
    _typingStopTimer = Timer(const Duration(seconds: 2), () => _emitTyping(false));
  }

  Future<void> _send() async {
    final text = _ctrl.text.trim();
    if (text.isEmpty) return;
    _ctrl.clear();
    _emitTyping(false);
    _typingStopTimer?.cancel();
    await ref.read(supportChatProvider.notifier).sendMessage(text);
    _scrollToBottom();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(supportChatProvider);
    final ticket = state.ticket;
    final isClosed = ticket != null && !ticket.isOpen;

    // Auto-scroll on new messages or when admin starts typing
    ref.listen(supportChatProvider, (prev, next) {
      final newMsg = (prev?.messages.length ?? 0) < next.messages.length;
      final typingStarted = (prev?.adminTyping ?? false) == false && next.adminTyping;
      if (newMsg || typingStarted) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToBottom());
      }
    });

    return Scaffold(
      backgroundColor: context.jf.bg,
      appBar: AppBar(
        backgroundColor: context.jf.surface,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_ios_new, size: 20, color: context.jf.textPrimary),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Row(children: [
              Text(context.l10n.text('Support'),
                  style: TextStyle(color: context.jf.textPrimary, fontWeight: FontWeight.w700, fontSize: 16)),
              const SizedBox(width: 8),
              if (ticket != null)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                  decoration: BoxDecoration(
                      color: context.jf.brand.withAlpha(20), borderRadius: BorderRadius.circular(20)),
                  child: Text(ticket.ticketNo,
                      style: TextStyle(
                          fontSize: 10, color: context.jf.brand, fontWeight: FontWeight.w700, letterSpacing: 0.4)),
                ),
            ]),
            if (state.adminTyping)
              Row(children: [
                _TypingDotsSmall(),
                SizedBox(width: 4),
                Text(context.l10n.text('Support is typing...'),
                    style: TextStyle(color: context.jf.brand, fontSize: 11, fontWeight: FontWeight.w500)),
              ])
            else if (isClosed)
              Text(context.l10n.text('Ticket closed'),
                  style: TextStyle(color: context.jf.textSecondary, fontSize: 11, fontWeight: FontWeight.w500))
            else
              Text(context.l10n.text('Typically replies within minutes'),
                  style: TextStyle(color: context.jf.success, fontSize: 11, fontWeight: FontWeight.w500)),
          ],
        ),
        centerTitle: false,
        bottom: PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, color: context.jf.divider),
        ),
      ),
      body: Column(
        children: [
          if (ticket?.subject != null && ticket!.subject!.isNotEmpty)
            Container(
              width: double.infinity,
              color: context.jf.brand.withAlpha(10),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Row(children: [
                Icon(Icons.subject_rounded, size: 14, color: context.jf.brand),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(ticket.subject!,
                      style: TextStyle(fontSize: 12, color: context.jf.brand, fontWeight: FontWeight.w600),
                      overflow: TextOverflow.ellipsis),
                ),
              ]),
            ),
          Expanded(
            child: state.isLoading
                ? Center(child: CircularProgressIndicator(color: context.jf.brand))
                : ListView.builder(
                    controller: _scrollCtrl,
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                    itemCount: state.messages.length + (state.adminTyping ? 1 : 0) + (isClosed ? 1 : 0),
                    itemBuilder: (_, i) {
                      if (i < state.messages.length) {
                        return _MessageBubble(msg: state.messages[i]);
                      }
                      // Typing indicator bubble
                      if (state.adminTyping && i == state.messages.length) {
                        return const _TypingBubble();
                      }
                      // Closed banner
                      return _ClosedBanner(closedAt: ticket?.closedAt);
                    },
                  ),
          ),
          _Composer(
            controller: _ctrl,
            sending: state.sending,
            disabled: isClosed,
            onChanged: _onTextChanged,
            onSend: _send,
          ),
        ],
      ),
    );
  }
}

// ── Composer ──────────────────────────────────────────────────────────────────

class _Composer extends StatelessWidget {
  final TextEditingController controller;
  final bool sending;
  final bool disabled;
  final ValueChanged<String> onChanged;
  final VoidCallback onSend;

  const _Composer({
    required this.controller,
    required this.sending,
    required this.disabled,
    required this.onChanged,
    required this.onSend,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: context.jf.surface,
        border: Border(top: BorderSide(color: context.jf.divider)),
      ),
      padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            Expanded(
              child: TextField(
                controller: controller,
                minLines: 1,
                maxLines: 4,
                enabled: !disabled,
                textCapitalization: TextCapitalization.sentences,
                onChanged: onChanged,
                onSubmitted: (_) => onSend(),
                decoration: InputDecoration(
                  hintText: disabled ? 'This ticket is closed' : 'Type a message...',
                  hintStyle: const TextStyle(color: Color(0xFFBDBDBD), fontSize: 14),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  fillColor: disabled ? context.jf.surfaceAlt : context.jf.bg,
                  filled: true,
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(22), borderSide: BorderSide(color: context.jf.divider)),
                  enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(22), borderSide: BorderSide(color: context.jf.divider)),
                  focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(22), borderSide: BorderSide(color: context.jf.brand)),
                ),
              ),
            ),
            const SizedBox(width: 6),
            GestureDetector(
              onTap: (sending || disabled) ? null : onSend,
              child: Container(
                width: 44, height: 44,
                decoration: BoxDecoration(
                  color: disabled ? context.jf.divider : context.jf.brand,
                  shape: BoxShape.circle,
                ),
                child: sending
                    ? const Center(
                        child: SizedBox(
                          width: 18, height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        ),
                      )
                    : const Icon(Icons.send_rounded, color: Colors.white, size: 20),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Message bubble ────────────────────────────────────────────────────────────

class _MessageBubble extends StatelessWidget {
  final SupportMessage msg;
  const _MessageBubble({required this.msg});

  @override
  Widget build(BuildContext context) {
    final isHero = msg.sender == SupportSender.hero;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        mainAxisAlignment: isHero ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!isHero) ...[
            CircleAvatar(
              radius: 14,
              backgroundColor: context.jf.brandFill,
              child: Icon(Icons.support_agent, size: 16, color: Colors.white),
            ),
            const SizedBox(width: 8),
          ],
          Flexible(
            child: Container(
              constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.7),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: isHero ? context.jf.brand : context.jf.surface,
                borderRadius: BorderRadius.only(
                  topLeft: const Radius.circular(14),
                  topRight: const Radius.circular(14),
                  bottomLeft: Radius.circular(isHero ? 14 : 4),
                  bottomRight: Radius.circular(isHero ? 4 : 14),
                ),
                border: isHero ? null : Border.all(color: context.jf.divider),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    msg.text,
                    style: TextStyle(
                      fontSize: 14,
                      color: isHero ? Colors.white : context.jf.textPrimary,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(context.l10n.text(DateFormat('h:mm a').format(msg.createdAt)),
                    style: TextStyle(
                      fontSize: 10,
                      color: isHero ? Colors.white70 : context.jf.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Typing indicator bubble (in chat) ─────────────────────────────────────────

class _TypingBubble extends StatelessWidget {
  const _TypingBubble();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 14,
            backgroundColor: context.jf.brandFill,
            child: Icon(Icons.support_agent, size: 16, color: Colors.white),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: context.jf.surface,
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(14),
                topRight: Radius.circular(14),
                bottomLeft: Radius.circular(4),
                bottomRight: Radius.circular(14),
              ),
              border: Border.all(color: context.jf.divider),
            ),
            child: const _TypingDots(),
          ),
        ],
      ),
    );
  }
}

// ── Animated typing dots — bouncing animation ────────────────────────────────

class _TypingDots extends StatefulWidget {
  const _TypingDots();

  @override
  State<_TypingDots> createState() => _TypingDotsState();
}

class _TypingDotsState extends State<_TypingDots> with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    )..repeat();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 32, height: 10,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _Dot(controller: _ctrl, offset: 0.0),
          const SizedBox(width: 4),
          _Dot(controller: _ctrl, offset: 0.18),
          const SizedBox(width: 4),
          _Dot(controller: _ctrl, offset: 0.36),
        ],
      ),
    );
  }
}

class _Dot extends StatelessWidget {
  final AnimationController controller;
  final double offset;
  const _Dot({required this.controller, required this.offset});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (_, __) {
        // Phase shifted progress
        final t = (controller.value + offset) % 1.0;
        // Bounce up between t=0.0..0.3, return at 0.3..0.6, idle otherwise
        double bounce;
        double opacity;
        if (t < 0.3) {
          bounce = -4.0 * (t / 0.3);
          opacity = 0.35 + 0.65 * (t / 0.3);
        } else if (t < 0.6) {
          bounce = -4.0 + 4.0 * ((t - 0.3) / 0.3);
          opacity = 1.0 - 0.65 * ((t - 0.3) / 0.3);
        } else {
          bounce = 0;
          opacity = 0.35;
        }
        return Transform.translate(
          offset: Offset(0, bounce),
          child: Opacity(
            opacity: opacity,
            child: Container(
              width: 6, height: 6,
              decoration: BoxDecoration(color: context.jf.brand, shape: BoxShape.circle),
            ),
          ),
        );
      },
    );
  }
}

// Small variant used in the app bar subtitle
class _TypingDotsSmall extends StatelessWidget {
  const _TypingDotsSmall();

  @override
  Widget build(BuildContext context) {
    return const SizedBox(width: 24, height: 10, child: _TypingDots());
  }
}

// ── Closed banner ─────────────────────────────────────────────────────────────

class _ClosedBanner extends StatelessWidget {
  final DateTime? closedAt;
  const _ClosedBanner({this.closedAt});

  @override
  Widget build(BuildContext context) {
    final txt = closedAt != null
        ? 'This ticket was closed on ${DateFormat('MMM d, yyyy').format(closedAt!)}'
        : 'This ticket has been closed';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: context.jf.surfaceAlt,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.check_circle, size: 14, color: context.jf.textSecondary),
            const SizedBox(width: 6),
            Text(txt,
                style: TextStyle(fontSize: 12, color: context.jf.textSecondary, fontWeight: FontWeight.w500)),
          ]),
        ),
      ),
    );
  }
}
