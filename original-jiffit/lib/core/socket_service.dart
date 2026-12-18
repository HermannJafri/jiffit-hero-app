import 'package:socket_io_client/socket_io_client.dart' as io;
import 'api_endpoints.dart';

class SocketService {
  static final SocketService _instance = SocketService._internal();
  factory SocketService() => _instance;
  SocketService._internal();

  io.Socket? _socket;

  io.Socket get socket {
    final current = _socket;
    if (current == null) throw StateError('Socket is not connected');
    return current;
  }

  io.Socket _createSocket(String accessToken) {
    // Derive socket URL from baseUrl (strip /api/v1)
    final socketUrl = APIEndpoints.baseUrl.replaceAll('/api/v1', '');
    return io.io(
      socketUrl,
      io.OptionBuilder()
          .setTransports(['websocket', 'polling'])
          .setAuth({'token': accessToken})
          .disableAutoConnect()
          .build(),
    );
  }

  /// Rebuild the authenticated socket for every account session so callbacks
  /// and room membership from an earlier hero cannot survive account switch.
  void connect(String accessToken) {
    disconnect();
    _socket = _createSocket(accessToken);
    _socket!.onConnect((_) {
      _socket!.emit('join:hero');
    });
    _socket!.onConnectError((_) {
      // The auth provider refresh/logout lifecycle rebuilds the socket with a
      // current token; never fall back to an unauthenticated connection.
    });
    _socket!.connect();
  }

  void disconnect() {
    _socket?.clearListeners();
    _socket?.disconnect();
    _socket?.dispose();
    _socket = null;
  }

  void on(String event, Function(dynamic) handler) {
    socket.on(event, handler);
  }

  void off(String event) {
    socket.off(event);
  }

  bool get isConnected => _socket?.connected ?? false;
}

final socketService = SocketService();
