import 'dart:convert';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:socket_io_client/socket_io_client.dart' as io;
import 'package:url_launcher/url_launcher.dart';

void main() {
  runApp(const VdsChatApp());
}

class VdsChatApp extends StatelessWidget {
  const VdsChatApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Командный Чат',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: const Color(0xFF0F172A),
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFF3B82F6),
          surface: Color(0xFF1E293B),
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFF1E293B),
          elevation: 0,
        ),
      ),
      home: const BootstrapScreen(),
    );
  }
}

class BootstrapScreen extends StatefulWidget {
  const BootstrapScreen({super.key});

  @override
  State<BootstrapScreen> createState() => _BootstrapScreenState();
}

class _BootstrapScreenState extends State<BootstrapScreen> {
  @override
  void initState() {
    super.initState();
    _checkSession();
  }

  Future<void> _checkSession() async {
    final prefs = await SharedPreferences.getInstance();
    final serverUrl = prefs.getString('server_url');
    final token = prefs.getString('token');
    final userRaw = prefs.getString('user');

    if (!mounted) return;
    if (serverUrl != null && token != null && userRaw != null) {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => ChatHomeScreen(
            serverUrl: serverUrl,
            token: token,
            me: Map<String, dynamic>.from(jsonDecode(userRaw)),
          ),
        ),
      );
    } else {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => AuthScreen(initialServer: serverUrl)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return const Scaffold(body: Center(child: CircularProgressIndicator()));
  }
}

// ======================= ЭКРАН ВХОДА / РЕГИСТРАЦИИ =======================
class AuthScreen extends StatefulWidget {
  final String? initialServer;
  const AuthScreen({super.key, this.initialServer});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  late final TextEditingController _serverCtrl;
  final _userCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  final _inviteCtrl = TextEditingController();
  bool _isRegister = false;
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _serverCtrl = TextEditingController(
      text: widget.initialServer ?? 'https://chat.yourdomain.ru',
    );
  }

  String get _cleanUrl => _serverCtrl.text.trim().replaceAll(RegExp(r'/+$'), '');

  Future<void> _submit() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final endpoint = _isRegister ? '/api/register' : '/api/login';
      final res = await http
          .post(
            Uri.parse('$_cleanUrl$endpoint'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'username': _userCtrl.text.trim(),
              'password': _passCtrl.text,
              'inviteCode': _inviteCtrl.text.trim(),
            }),
          )
          .timeout(const Duration(seconds: 12));

      final data = jsonDecode(res.body);
      if (res.statusCode != 200) {
        setState(() => _error = data['error']?.toString() ?? 'Ошибка сервера');
        return;
      }

      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('server_url', _cleanUrl);
      await prefs.setString('token', data['token']);
      await prefs.setString('user', jsonEncode(data['user']));

      if (!mounted) return;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => ChatHomeScreen(
            serverUrl: _cleanUrl,
            token: data['token'],
            me: Map<String, dynamic>.from(data['user']),
          ),
        ),
      );
    } catch (e) {
      setState(() => _error = 'Не удалось подключиться к VDS: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 380),
            child: Card(
              color: const Color(0xFF1E293B),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _isRegister ? 'Регистрация' : 'Вход в чат',
                      style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: _serverCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Адрес сервера VDS',
                        hintText: 'https://chat.yourdomain.ru',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _userCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Логин',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _passCtrl,
                      obscureText: true,
                      onSubmitted: (_) => _submit(),
                      decoration: const InputDecoration(
                        labelText: 'Пароль',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    if (_isRegister) ...[
                      const SizedBox(height: 12),
                      TextField(
                        controller: _inviteCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Код приглашения (если задан)',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ],
                    if (_error != null) ...[
                      const SizedBox(height: 12),
                      Text(_error!, style: const TextStyle(color: Colors.redAccent)),
                    ],
                    const SizedBox(height: 18),
                    SizedBox(
                      width: double.infinity,
                      height: 46,
                      child: ElevatedButton(
                        onPressed: _loading ? null : _submit,
                        child: _loading
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : Text(_isRegister ? 'Создать аккаунт' : 'Войти'),
                      ),
                    ),
                    TextButton(
                      onPressed: () => setState(() {
                        _isRegister = !_isRegister;
                        _error = null;
                      }),
                      child: Text(
                        _isRegister
                            ? 'Уже есть аккаунт? Войти'
                            : 'Нет аккаунта? Зарегистрироваться',
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ======================= ОСНОВНОЙ ЭКРАН ЧАТА =======================
class ChatHomeScreen extends StatefulWidget {
  final String serverUrl;
  final String token;
  final Map<String, dynamic> me;

  const ChatHomeScreen({
    super.key,
    required this.serverUrl,
    required this.token,
    required this.me,
  });

  @override
  State<ChatHomeScreen> createState() => _ChatHomeScreenState();
}

class _ChatHomeScreenState extends State<ChatHomeScreen> {
  io.Socket? _socket;
  List> _rooms = [];
  List> _users = [];
  List> _messages = [];
  int? _currentRoomId;
  int _onlineCount = 0;
  bool _uploading = false;

  final _msgCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();

  Map<String, String> get _authHeaders => {
        'Authorization': 'Bearer ${widget.token}',
        'Content-Type': 'application/json',
      };

  @override
  void initState() {
    super.initState();
    _initSocket();
    _loadInitialData();
  }

  @override
  void dispose() {
    _socket?.disconnect();
    _socket?.dispose();
    _msgCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _initSocket() {
    _socket = io.io(
      widget.serverUrl,
      io.OptionBuilder()
          .setTransports(['websocket'])
          .setAuth({'token': widget.token})
          .disableAutoConnect()
          .build(),
    );

    _socket!.on('new_message', (data) {
      if (!mounted) return;
      final msg = Map<String, dynamic>.from(data);
      if (msg['room_id'] == _currentRoomId) {
        setState(() => _messages.add(msg));
        _scrollToBottom();
      }
    });

    _socket!.on('room_created', (data) {
      if (!mounted) return;
      final room = Map<String, dynamic>.from(data);
      if (!_rooms.any((r) => r['id'] == room['id'])) {
        setState(() => _rooms.add(room));
      }
    });

    _socket!.on('online_users', (data) {
      if (!mounted) return;
      setState(() => _onlineCount = (data as List).length);
    });

    _socket!.connect();
  }

  Future<void> _loadInitialData() async {
    final roomsRes = await http.get(
      Uri.parse('${widget.serverUrl}/api/rooms'),
      headers: _authHeaders,
    );
    final usersRes = await http.get(
      Uri.parse('${widget.serverUrl}/api/users'),
      headers: _authHeaders,
    );

    if (roomsRes.statusCode == 401) {
      _logout();
      return;
    }

    if (!mounted) return;
    setState(() {
      _rooms = List>.from(jsonDecode(roomsRes.body));
      _users = List>.from(jsonDecode(usersRes.body));
    });

    if (_rooms.isNotEmpty) {
      _selectRoom(_rooms.first['id'] as int);
    }
  }

  Future<void> _selectRoom(int roomId) async {
    setState(() {
      _currentRoomId = roomId;
      _messages = [];
    });

    _socket?.emit('join_room', roomId);

    final res = await http.get(
      Uri.parse('${widget.serverUrl}/api/rooms/$roomId/messages'),
      headers: _authHeaders,
    );

    if (!mounted || res.statusCode != 200) return;
    setState(() {
      _messages = List>.from(jsonDecode(res.body));
    });
    _scrollToBottom();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollCtrl.hasClients) {
        _scrollCtrl.animateTo(
          _scrollCtrl.position.maxScrollExtent,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _sendText() {
    final text = _msgCtrl.text.trim();
    if (text.isEmpty || _currentRoomId == null) return;
    _socket?.emit('send_message', {
      'room_id': _currentRoomId,
      'content': text,
    });
    _msgCtrl.clear();
  }

  Future<void> _pickAndSendFile() async {
    if (_currentRoomId == null || _uploading) return;
    final result = await FilePicker.platform.pickFiles();
    if (result == null || result.files.single.path == null) return;

    setState(() => _uploading = true);
    try {
      final req = http.MultipartRequest(
        'POST',
        Uri.parse('${widget.serverUrl}/api/upload'),
      );
      req.headers['Authorization'] = 'Bearer ${widget.token}';
      req.files.add(
        await http.MultipartFile.fromPath('file', result.files.single.path!),
      );

      final streamed = await req.send();
      final body = await streamed.stream.bytesToString();
      if (streamed.statusCode == 200) {
        final uploaded = Map<String, dynamic>.from(jsonDecode(body));
        _socket?.emit('send_message', {
          'room_id': _currentRoomId,
          'content': '',
          ...uploaded,
        });
      }
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _openCreateRoomDialog() async {
    final usersRes = await http.get(
      Uri.parse('${widget.serverUrl}/api/users'),
      headers: _authHeaders,
    );
    if (usersRes.statusCode == 200 && mounted) {
      _users = List>.from(jsonDecode(usersRes.body));
    }

    final nameCtrl = TextEditingController();
    String roomType = 'public';
    final selectedMemberIds = <int>{};

    if (!mounted) return;
    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: const Color(0xFF1E293B),
          title: const Text('Новая комната'),
          content: SizedBox(
            width: 340,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Название канала или группы',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  value: roomType,
                  decoration: const InputDecoration(border: OutlineInputBorder()),
                  items: const [
                    DropdownMenuItem(value: 'public', child: Text('# Публичный канал')),
                    DropdownMenuItem(value: 'private', child: Text('🔒 Приватная группа')),
                  ],
                  onChanged: (v) => setDialogState(() => roomType = v ?? 'public'),
                ),
                if (roomType == 'private') ...[
                  const SizedBox(height: 12),
                  SizedBox(
                    height: 160,
                    child: ListView(
                      children: _users
                          .where((u) => u['id'] != widget.me['id'])
                          .map(
                            (u) => CheckboxListTile(
                              dense: true,
                              title: Text(u['username']),
                              value: selectedMemberIds.contains(u['id']),
                              onChanged: (checked) {
                                setDialogState(() {
                                  if (checked == true) {
                                    selectedMemberIds.add(u['id'] as int);
                                  } else {
                                    selectedMemberIds.remove(u['id']);
                                  }
                                });
                              },
                            ),
                          )
                          .toList(),
                    ),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Отмена'),
            ),
            ElevatedButton(
              onPressed: () async {
                final name = nameCtrl.text.trim();
                if (name.isEmpty) return;
                final res = await http.post(
                  Uri.parse('${widget.serverUrl}/api/rooms'),
                  headers: _authHeaders,
                  body: jsonEncode({
                    'name': name,
                    'type': roomType,
                    'memberIds': selectedMemberIds.toList(),
                  }),
                );
                if (res.statusCode == 200 && ctx.mounted) {
                  final created = Map<String, dynamic>.from(jsonDecode(res.body));
                  Navigator.pop(ctx);
                  _selectRoom(created['id'] as int);
                }
              },
              child: const Text('Создать'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _logout() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('token');
    await prefs.remove('user');
    if (!mounted) return;
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (_) => AuthScreen(initialServer: widget.serverUrl),
      ),
    );
  }

  Color _parseColor(String? hex) {
    try {
      final clean = (hex ?? '#3b82f6').replaceFirst('#', '');
      return Color(int.parse('FF$clean', radix: 16));
    } catch (_) {
      return const Color(0xFF3B82F6);
    }
  }

  String _formatTime(String? raw) {
    if (raw == null || raw.isEmpty) return '';
    final dt = DateTime.tryParse('${raw.replaceFirst(' ', 'T')}Z')?.toLocal();
    if (dt == null) return '';
    final h = dt.hour.toString().padLeft(2, '0');
    final m = dt.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  Widget _buildSidebar({required bool isDrawer}) {
    final publicRooms = _rooms.where((r) => r['type'] == 'public').toList();
    final privateRooms = _rooms.where((r) => r['type'] == 'private').toList();

    return Container(
      width: 270,
      color: const Color(0xFF1E293B),
      child: SafeArea(
        child: Column(
          children: [
            ListTile(
              title: const Text(
                'Командный Чат',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
              ),
              trailing: IconButton(
                icon: const Icon(Icons.add_circle_outline),
                tooltip: 'Создать комнату',
                onPressed: _openCreateRoomDialog,
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(8),
                children: [
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    child: Text('КАНАЛЫ', style: TextStyle(fontSize: 11, color: Colors.grey)),
                  ),
                  ...publicRooms.map((r) => _roomTile(r, isDrawer)),
                  const Padding(
                    padding: EdgeInsets.fromLTRB(10, 14, 10, 6),
                    child: Text('ПРИВАТНЫЕ ГРУППЫ', style: TextStyle(fontSize: 11, color: Colors.grey)),
                  ),
                  ...privateRooms.map((r) => _roomTile(r, isDrawer)),
                ],
              ),
            ),
            const Divider(height: 1),
            ListTile(
              dense: true,
              leading: CircleAvatar(
                radius: 14,
                backgroundColor: _parseColor(widget.me['avatar_color']),
                child: Text(
                  widget.me['username'][0].toString().toUpperCase(),
                  style: const TextStyle(fontSize: 12, color: Colors.white),
                ),
              ),
              title: Text(widget.me['username']),
              trailing: IconButton(
                icon: const Icon(Icons.logout, color: Colors.redAccent, size: 20),
                onPressed: _logout,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _roomTile(Map<String, dynamic> room, bool isDrawer) {
    final active = room['id'] == _currentRoomId;
    final prefix = room['type'] == 'private' ? '🔒 ' : '# ';
    return ListTile(
      dense: true,
      selected: active,
      selectedTileColor: const Color(0xFF334155),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      title: Text('$prefix${room['name']}'),
      onTap: () {
        _selectRoom(room['id'] as int);
        if (isDrawer) Navigator.pop(context);
      },
    );
  }

  Widget _buildMessageItem(Map<String, dynamic> m) {
    final fileUrl = m['file_url'] as String?;
    final fileMime = (m['file_mime'] as String?) ?? '';
    final fileName = (m['file_name'] as String?) ?? 'Файл';
    final fullFileUrl = fileUrl != null ? '${widget.serverUrl}$fileUrl' : null;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 18,
            backgroundColor: _parseColor(m['avatar_color']),
            child: Text(
              (m['username'] as String)[0].toUpperCase(),
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      m['username'],
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      _formatTime(m['created_at']),
                      style: const TextStyle(color: Colors.grey, fontSize: 11),
                    ),
                  ],
                ),
                if ((m['content'] as String?)?.isNotEmpty == true)
                  Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: SelectableText(
                      m['content'],
                      style: const TextStyle(fontSize: 15, height: 1.35),
                    ),
                  ),
                if (fullFileUrl != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: fileMime.startsWith('image/')
                        ? GestureDetector(
                            onTap: () => launchUrl(
                              Uri.parse(fullFileUrl),
                              mode: LaunchMode.externalApplication,
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(10),
                              child: Image.network(
                                fullFileUrl,
                                width: 260,
                                fit: BoxFit.cover,
                              ),
                            ),
                          )
                        : OutlinedButton.icon(
                            icon: const Icon(Icons.insert_drive_file_outlined, size: 18),
                            label: Text(fileName, overflow: TextOverflow.ellipsis),
                            onPressed: () => launchUrl(
                              Uri.parse(fullFileUrl),
                              mode: LaunchMode.externalApplication,
                            ),
                          ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDesktop = MediaQuery.of(context).size.width >= 760;
    final currentRoom = _rooms.cast?>().firstWhere(
          (r) => r?['id'] == _currentRoomId,
          orElse: () => null,
        );
    final roomTitle = currentRoom == null
        ? 'Выберите комнату'
        : '${currentRoom['type'] == 'private' ? '🔒 ' : '# '}${currentRoom['name']}';

    final chatBody = Column(
      children: [
        Expanded(
          child: ListView.builder(
            controller: _scrollCtrl,
            padding: const EdgeInsets.all(14),
            itemCount: _messages.length,
            itemBuilder: (_, i) => _buildMessageItem(_messages[i]),
          ),
        ),
        Container(
          color: const Color(0xFF1E293B),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          child: SafeArea(
            top: false,
            child: Row(
              children: [
                IconButton(
                  icon: _uploading
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.attach_file),
                  onPressed: _pickAndSendFile,
                ),
                Expanded(
                  child: TextField(
                    controller: _msgCtrl,
                    textInputAction: TextInputAction.send,
                    onSubmitted: (_) => _sendText(),
                    decoration: InputDecoration(
                      hintText: 'Написать сообщение...',
                      filled: true,
                      fillColor: const Color(0xFF0F172A),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  icon: const Icon(Icons.send),
                  onPressed: _sendText,
                ),
              ],
            ),
          ),
        ),
      ],
    );

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(roomTitle, style: const TextStyle(fontSize: 16)),
            Text(
              'В сети: $_onlineCount',
              style: const TextStyle(fontSize: 12, color: Colors.greenAccent),
            ),
          ],
        ),
      ),
      drawer: isDesktop ? null : Drawer(child: _buildSidebar(isDrawer: true)),
      body: isDesktop
          ? Row(
              children: [
                _buildSidebar(isDrawer: false),
                const VerticalDivider(width: 1),
                Expanded(child: chatBody),
              ],
            )
          : chatBody,
    );
  }
}
