import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/api_client.dart' show dio;
import '../../../core/api_endpoints.dart';

enum SupportSender { hero, admin }
enum TicketStatus { open, closed }

class SupportMessage {
  final int id;
  final SupportSender sender;
  final String text;
  final DateTime createdAt;

  const SupportMessage({
    required this.id,
    required this.sender,
    required this.text,
    required this.createdAt,
  });

  factory SupportMessage.fromJson(Map<String, dynamic> j) => SupportMessage(
        id: j['id'] as int,
        sender: (j['senderType'] as String?) == 'ADMIN' ? SupportSender.admin : SupportSender.hero,
        text: j['text'] as String,
        createdAt: DateTime.parse(j['createdAt'] as String),
      );
}

class SupportTicket {
  final int id;
  final String ticketNo;
  final String? subject;
  final TicketStatus status;
  final String? lastMessage;
  final DateTime lastMessageAt;
  final int unreadByHero;
  final DateTime? closedAt;
  final DateTime createdAt;

  const SupportTicket({
    required this.id,
    required this.ticketNo,
    this.subject,
    required this.status,
    this.lastMessage,
    required this.lastMessageAt,
    required this.unreadByHero,
    this.closedAt,
    required this.createdAt,
  });

  bool get isOpen => status == TicketStatus.open;

  factory SupportTicket.fromJson(Map<String, dynamic> j) => SupportTicket(
        id: j['id'] as int,
        ticketNo: j['ticketNo'] as String? ?? 'TKT-${j['id']}',
        subject: j['subject'] as String?,
        status: (j['status'] as String?) == 'CLOSED' ? TicketStatus.closed : TicketStatus.open,
        lastMessage: j['lastMessage'] as String?,
        lastMessageAt: DateTime.parse(j['lastMessageAt'] as String),
        unreadByHero: (j['unreadByHero'] as num?)?.toInt() ?? 0,
        closedAt: j['closedAt'] != null ? DateTime.parse(j['closedAt'] as String) : null,
        createdAt: DateTime.parse(j['createdAt'] as String),
      );
}

// ─── Tickets list ─────────────────────────────────────────────────────────────

final ticketsProvider = FutureProvider<List<SupportTicket>>((ref) async {
  try {
    final res = await dio.get(APIEndpoints.supportTickets);
    final list = (res.data['data'] as List?) ?? [];
    return list.map((e) => SupportTicket.fromJson(e as Map<String, dynamic>)).toList();
  } catch (_) {
    return [];
  }
});

// ─── Single ticket chat state ─────────────────────────────────────────────────

class SupportChatState {
  final SupportTicket? ticket;
  final List<SupportMessage> messages;
  final bool isLoading;
  final bool sending;
  final bool adminTyping;
  final String? error;

  const SupportChatState({
    this.ticket,
    this.messages = const [],
    this.isLoading = false,
    this.sending = false,
    this.adminTyping = false,
    this.error,
  });

  SupportChatState copyWith({
    SupportTicket? ticket,
    List<SupportMessage>? messages,
    bool? isLoading,
    bool? sending,
    bool? adminTyping,
    String? error,
    bool clearAdminTyping = false,
  }) =>
      SupportChatState(
        ticket: ticket ?? this.ticket,
        messages: messages ?? this.messages,
        isLoading: isLoading ?? this.isLoading,
        sending: sending ?? this.sending,
        adminTyping: clearAdminTyping ? false : (adminTyping ?? this.adminTyping),
        error: error,
      );
}

class SupportChatNotifier extends StateNotifier<SupportChatState> {
  SupportChatNotifier() : super(const SupportChatState());

  Future<void> load(int ticketId) async {
    state = state.copyWith(isLoading: true, error: null);
    try {
      final res = await dio.get(APIEndpoints.supportTicketById(ticketId));
      final data = res.data['data'] as Map<String, dynamic>;
      final list = (data['messages'] as List?) ?? [];
      final msgs = list.map((e) => SupportMessage.fromJson(e as Map<String, dynamic>)).toList();
      state = SupportChatState(
        ticket: SupportTicket.fromJson(data),
        messages: msgs,
      );
    } catch (e) {
      state = state.copyWith(isLoading: false, error: 'Failed to load chat');
    }
  }

  /// Creates a brand-new ticket. Optionally posts an initial message.
  Future<SupportTicket?> createTicket({String? subject, String? firstMessage}) async {
    try {
      final res = await dio.post(APIEndpoints.supportTickets, data: {
        if (subject != null && subject.isNotEmpty) 'subject': subject,
        if (firstMessage != null && firstMessage.isNotEmpty) 'message': firstMessage,
      });
      final ticket = SupportTicket.fromJson(res.data['data'] as Map<String, dynamic>);
      // Re-load to fetch any initial message
      await load(ticket.id);
      return state.ticket;
    } catch (_) {
      return null;
    }
  }

  Future<void> sendMessage(String text) async {
    final t = state.ticket;
    if (t == null || text.trim().isEmpty) return;
    state = state.copyWith(sending: true);
    try {
      final res = await dio.post(APIEndpoints.supportTicketMessages(t.id), data: {'text': text});
      final msg = SupportMessage.fromJson(res.data['data'] as Map<String, dynamic>);
      // Avoid duplicate if socket echo arrives first
      if (!state.messages.any((m) => m.id == msg.id)) {
        state = state.copyWith(
          sending: false,
          messages: [...state.messages, msg],
        );
      } else {
        state = state.copyWith(sending: false);
      }
    } catch (_) {
      state = state.copyWith(sending: false, error: 'Failed to send');
    }
  }

  void onIncomingMessage(Map<String, dynamic> json) {
    final t = state.ticket;
    if (t == null) return;
    try {
      final msg = SupportMessage.fromJson(json);
      if (state.messages.any((m) => m.id == msg.id)) return;
      state = state.copyWith(
        messages: [...state.messages, msg],
        clearAdminTyping: true,
      );
    } catch (_) {}
  }

  void setAdminTyping(bool typing) {
    if (state.adminTyping == typing) return;
    state = state.copyWith(adminTyping: typing);
  }

  void clear() {
    state = const SupportChatState();
  }
}

final supportChatProvider = StateNotifierProvider<SupportChatNotifier, SupportChatState>(
  (_) => SupportChatNotifier(),
);
