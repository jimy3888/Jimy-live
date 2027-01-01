import 'dart:async';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'auth_gate.dart' show AuthGate;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  const supabaseKey = String.fromEnvironment('SUPABASE_ANON_KEY');
  if (supabaseUrl.isEmpty || supabaseKey.isEmpty) {
    runApp(const MaterialApp(home: Scaffold(body: Center(child: Text('Supabase setup is missing. Please rebuild from GitHub Actions.')))));
    return;
  }
  await Supabase.initialize(url: supabaseUrl, publishableKey: supabaseKey);
  runApp(const JimyLiveApp());
}

class JimyLiveApp extends StatelessWidget {
  const JimyLiveApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'JIMY LIVE',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF873E9B)),
      useMaterial3: true,
      scaffoldBackgroundColor: const Color(0xFFF8F6FA),
    ),
    home: const AuthGate(home: MainScreen()),
  );
}

class MainScreen extends StatefulWidget {
  const MainScreen({super.key});
  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> {
  int tab = 0;
  int coins = 0;
  int diamonds = 0;
  int totalGiftCoins = 0;
  bool walletLoading = true;
  String displayName = 'JIMY LIVE Member';
  String? userRole;
  int? publicId;
  bool roleLoading = true;
  int roomCapacity = 20;

  @override
  void initState() {
    super.initState();
    _loadWallet();
    _loadRole();
    _loadPublicId();
  }

  Future<void> _loadWallet() async {
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) return;
    try {
      final row = await Supabase.instance.client
          .from('wallets')
          .select('coins, diamonds')
          .eq('user_id', user.id)
          .maybeSingle();
      if (!mounted) return;
      setState(() {
        coins = (row?['coins'] as num?)?.toInt() ?? 0;
        diamonds = (row?['diamonds'] as num?)?.toInt() ?? 0;
        walletLoading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => walletLoading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Wallet could not be loaded. Check your connection and wallet access.')),
      );
    }
  }

  Future<void> _loadPublicId() async {
    try {
      final value = await Supabase.instance.client.rpc('jimy_my_public_id');
      if (!mounted) return;
      setState(() => publicId = (value as num?)?.toInt());
    } catch (_) {
      // Public ID is available after its database migration is applied.
    }
  }

  Future<void> _loadRole() async {
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) {
      if (mounted) setState(() => roleLoading = false);
      return;
    }
    try {
      final row = await Supabase.instance.client
          .from('app_roles')
          .select('role')
          .eq('user_id', user.id)
          .maybeSingle();
      if (!mounted) return;
      setState(() {
        userRole = row?['role'] as String?;
        roleLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => roleLoading = false);
    }
  }

  void spendGift(int amount) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Live gift sending is not enabled yet. A room receiver must be connected first.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      HomePage(coins: coins, diamonds: diamonds, walletLoading: walletLoading, onRooms: () => setState(() => tab = 1), onPrivateCall: () => _privateCall(context)),
      RoomsPage(onJoin: (room) {
        final capacity = (room['capacity'] as num?)?.toInt() ?? 10;
        setState(() => roomCapacity = capacity);
        Navigator.of(context).push(MaterialPageRoute(builder: (_) => RoomPage(
          roomId: room['id'].toString(),
          hostId: room['host_id'].toString(),
          roomName: (room['room_name'] ?? 'Voice room').toString(),
          capacity: capacity,
          onGift: spendGift,
        )));
      }),
      GiftsPage(coins: coins, onGift: spendGift),
      const CpPage(),
      WalletPage(coins: coins, diamonds: diamonds, loading: walletLoading, onRefresh: _loadWallet, onGift: spendGift),
      ProfilePage(name: displayName, publicId: publicId, gifts: totalGiftCoins, role: userRole, roleLoading: roleLoading, onEdit: _editProfile, onLogout: () async { await Supabase.instance.client.auth.signOut(); }, onCp: () { Navigator.of(context).push(MaterialPageRoute(builder: (_) => const CpPage())); }, onHost: () {
        Navigator.of(context).push(MaterialPageRoute(builder: (_) => const HostPage()));
      }, onAdmin: () {
        Navigator.of(context).push(MaterialPageRoute(builder: (_) => AdminPage(actorRole: userRole ?? 'user')));
      }, onAgency: () {
        Navigator.of(context).push(MaterialPageRoute(builder: (_) => AgencyPage(actorRole: userRole ?? 'user')));
      }, onRoles: () {
        Navigator.of(context).push(MaterialPageRoute(builder: (_) => RoleManagementPage(actorRole: userRole ?? 'user')));
      }),
    ];
    return Scaffold(
      appBar: AppBar(
        title: const Text('JIMY LIVE', style: TextStyle(fontWeight: FontWeight.w800)),
        actions: [Padding(
          padding: const EdgeInsets.only(right: 14),
          child: Chip(avatar: const Icon(Icons.monetization_on, color: Colors.amber), label: Text(walletLoading ? '...' : '$coins')),
        )],
      ),
      body: tab == 0 ? pages[0] : tab == 1 ? pages[1] : pages[5],
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (value) => setState(() => tab = value),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'Home'),
          NavigationDestination(icon: Icon(Icons.mic_none), selectedIcon: Icon(Icons.mic), label: 'Rooms'),
          NavigationDestination(icon: Icon(Icons.person_outline), selectedIcon: Icon(Icons.person), label: 'Me'),
        ],
      ),
    );
  }

  void _privateCall(BuildContext context) {
    showDialog<void>(context: context, builder: (dialogContext) => AlertDialog(
      title: const Text('Private voice call'),
      content: const Text('Private call screen preview. Real-time audio needs voice-service setup and user accounts.'),
      actions: [TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Close'))],
    ));
  }

  Future<void> _editProfile() async {
    final controller = TextEditingController(text: displayName);
    final result = await showDialog<String>(context: context, builder: (dialogContext) => AlertDialog(
      title: const Text('Edit profile'),
      content: TextField(controller: controller, maxLength: 30, decoration: const InputDecoration(labelText: 'Display name')),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(dialogContext, controller.text.trim()), child: const Text('Save')),
      ],
    ));
    if (result != null && result.isNotEmpty) setState(() => displayName = result);
  }
}

class HomePage extends StatelessWidget {
  const HomePage({super.key, required this.coins, required this.diamonds, required this.walletLoading, required this.onRooms, required this.onPrivateCall});
  final int coins;
  final int diamonds;
  final bool walletLoading;
  final VoidCallback onRooms;
  final VoidCallback onPrivateCall;
  @override
  Widget build(BuildContext context) => ListView(padding: const EdgeInsets.all(18), children: [
    Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        gradient: const LinearGradient(colors: [Color(0xFF6C3483), Color(0xFFAF7AC5)]),
        borderRadius: BorderRadius.circular(22),
      ),
      child: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Welcome to JIMY LIVE', style: TextStyle(color: Colors.white, fontSize: 23, fontWeight: FontWeight.bold)),
        SizedBox(height: 8),
        Text('Talk, meet friends and enjoy live rooms.', style: TextStyle(color: Colors.white)),
      ]),
    ),
    const SizedBox(height: 18),
    const Text('Quick actions', style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold)),
    Card(child: ListTile(leading: const CircleAvatar(child: Icon(Icons.mic)), title: const Text('Explore voice rooms'), subtitle: const Text('Choose 10, 12, 17 or 20 seats'), trailing: const Icon(Icons.chevron_right), onTap: onRooms)),
    Card(child: ListTile(leading: const CircleAvatar(child: Icon(Icons.call)), title: const Text('Private voice call'), subtitle: const Text('Open private call preview'), trailing: const Icon(Icons.chevron_right), onTap: onPrivateCall)),
    Card(child: ListTile(leading: const Icon(Icons.monetization_on, color: Colors.amber), title: const Text('Wallet balance'), subtitle: Text(walletLoading ? 'Loading wallet...' : '$coins coins · $diamonds diamonds'))),
    const Padding(padding: EdgeInsets.only(top: 16), child: Text('Preview build: voice, payments and withdrawals are not connected to live services yet.', style: TextStyle(color: Colors.black54))),
  ]);
}

class RoomsPage extends StatefulWidget {
  const RoomsPage({super.key, required this.onJoin});
  final ValueChanged<Map<String, dynamic>> onJoin;
  @override
  State<RoomsPage> createState() => _RoomsPageState();
}

class _RoomsPageState extends State<RoomsPage> {
  final nameController = TextEditingController();
  List<Map<String, dynamic>> rooms = [];
  bool loading = true;
  bool creating = false;

  @override
  void initState() {
    super.initState();
    _loadRooms();
  }

  @override
  void dispose() {
    nameController.dispose();
    super.dispose();
  }

  Future<void> _loadRooms() async {
    try {
      final data = await Supabase.instance.client
          .from('rooms')
          .select('id, host_id, room_name, capacity, is_live, created_at')
          .eq('is_live', true)
          .order('created_at', ascending: false);
      if (!mounted) return;
      setState(() {
        rooms = List<Map<String, dynamic>>.from(data);
        loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => loading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Rooms could not be loaded: $error')),
      );
    }
  }

  Future<void> _createRoom() async {
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) return;
    int capacity = 20;
    nameController.text = '';
    final selected = await showDialog<int>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(builder: (context, setDialogState) => AlertDialog(
        title: const Text('Create a voice room'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(
            controller: nameController,
            maxLength: 40,
            decoration: const InputDecoration(labelText: 'Room name', hintText: 'e.g. JIMY LIVE Lounge'),
          ),
          const SizedBox(height: 10),
          const Align(alignment: Alignment.centerLeft, child: Text('Total seats (host included):')),
          DropdownButtonFormField<int>(
            value: capacity,
            items: [10, 12, 17, 20].map((n) => DropdownMenuItem(value: n, child: Text('$n seats'))).toList(),
            onChanged: (value) { if (value != null) setDialogState(() => capacity = value); },
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancel')),
          FilledButton(onPressed: () {
            if (nameController.text.trim().isEmpty) return;
            Navigator.pop(dialogContext, capacity);
          }, child: const Text('Create room')),
        ],
      )),
    );
    if (selected == null) return;
    setState(() => creating = true);
    try {
      final existingRoom = await Supabase.instance.client.from('rooms').select('id, host_id, room_name, capacity, is_live, created_at').eq('host_id', user.id).eq('is_live', true).order('created_at', ascending: false).limit(1).maybeSingle();
      final Map<String, dynamic> createdRoom;
      if (existingRoom != null) {
        final updated = await Supabase.instance.client.from('rooms').update({'room_name': nameController.text.trim(), 'capacity': selected}).eq('id', existingRoom['id']).select('id, host_id, room_name, capacity, is_live, created_at').single();
        createdRoom = Map<String, dynamic>.from(updated);
      } else {
        final inserted = await Supabase.instance.client.from('rooms').insert({'host_id': user.id, 'room_name': nameController.text.trim(), 'capacity': selected, 'is_live': true}).select('id, host_id, room_name, capacity, is_live, created_at').single();
        createdRoom = Map<String, dynamic>.from(inserted);
      }
      await _loadRooms();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Room created successfully!')),
      );
      widget.onJoin(Map<String, dynamic>.from(createdRoom));
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Room create failed: $error')),
      );
    } finally {
      if (mounted) setState(() => creating = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListView(padding: const EdgeInsets.all(18), children: [
    const Text('Live voice rooms', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
    const SizedBox(height: 6),
    const Text('Create a room and choose its total seats. Host is included.'),
    const SizedBox(height: 12),
    FilledButton.icon(
      onPressed: creating ? null : _createRoom,
      icon: creating ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.add),
      label: Text(creating ? 'Creating...' : 'Create Room'),
    ),
    const SizedBox(height: 12),
    if (loading) const Center(child: Padding(padding: EdgeInsets.all(20), child: CircularProgressIndicator())),
    if (!loading && rooms.isEmpty) const Card(child: Padding(padding: EdgeInsets.all(18), child: Text('No live rooms yet. Create the first room!'))),
    ...rooms.map((room) {
      final capacity = (room['capacity'] as num?)?.toInt() ?? 10;
      return Card(child: ListTile(
        leading: const CircleAvatar(child: Icon(Icons.graphic_eq)),
        title: Text((room['room_name'] ?? 'Voice room').toString()),
        subtitle: Text('$capacity total seats · Host + up to ${capacity - 1} speakers'),
        trailing: FilledButton(onPressed: () => widget.onJoin(room), child: const Text('Open')),
      ));
    }),
    const SizedBox(height: 10),
    const Text('Room records are saved in Supabase. Live audio and real speaker seats will be connected in the next step.', style: TextStyle(color: Colors.black54)),
  ]);
}

class RoomPage extends StatefulWidget {
  const RoomPage({super.key, required this.roomId, required this.hostId, required this.roomName, required this.capacity, required this.onGift});
  final String roomId;
  final String hostId;
  final String roomName;
  final int capacity;
  final ValueChanged<int> onGift;
  @override
  State<RoomPage> createState() => _RoomPageState();
}

class _RoomPageState extends State<RoomPage> {
  bool muted = false;
  bool following = false;
  bool loadingSeats = true;
  bool changingSeat = false;
  bool isRoomAdmin = false;
  bool loadingRoomAdmins = false;
  Set<String> roomAdminIds = {};
  Map<int, String> occupants = {};
  Set<int> lockedSeats = {};
  List<Map<String, dynamic>> pendingSeatRequests = [];
  List<String> onlineRoomUsers = [];
  RealtimeChannel? presenceChannel;
  Map<String, int> roomDiamondsReceived = {};
  int totalRoomGiftCoins = 0;
  RealtimeChannel? seatChannel;
  RealtimeChannel? chatChannel;
  final chatController = TextEditingController();
  List<Map<String, dynamic>> messages = [];
  bool sendingMessage = false;
  Timer? seatRefreshTimer;
  Timer? presenceHeartbeatTimer;
  Timer? comboSendTimer;
  Map<String, dynamic>? activeComboGift;
  String? activeComboReceiver;
  int comboCount = 0;
  bool comboRequestInFlight = false;
  RealtimeChannel? giftChannel;
  RealtimeChannel? cpGiftChannel;
  final Set<String> handledCpGiftRequests = {};
  RealtimeChannel? emojiChannel;
  RealtimeChannel? privateMessageChannel;
  RealtimeChannel? micChannel;
  final Map<String, bool> micMutedUsers = {};
  bool forceMuted = false;
  final Map<String, String> activeSeatEmojis = {};
  static const Map<String, String> seatEmojiGifUrls = {
    '😀': 'https://fonts.gstatic.com/s/e/notoemoji/latest/1f600/512.gif',
    '😂': 'https://fonts.gstatic.com/s/e/notoemoji/latest/1f602/512.gif',
    '😍': 'https://fonts.gstatic.com/s/e/notoemoji/latest/1f60d/512.gif',
    '🥰': 'https://fonts.gstatic.com/s/e/notoemoji/latest/1f970/512.gif',
    '😎': 'https://fonts.gstatic.com/s/e/notoemoji/latest/1f60e/512.gif',
    '😭': 'https://fonts.gstatic.com/s/e/notoemoji/latest/1f62d/512.gif',
    '🔥': 'https://fonts.gstatic.com/s/e/notoemoji/latest/1f525/512.gif',
    '👏': 'https://fonts.gstatic.com/s/e/notoemoji/latest/1f44f/512.gif',
    '❤️': 'https://fonts.gstatic.com/s/e/notoemoji/latest/2764_fe0f/512.gif',
    '👍': 'https://fonts.gstatic.com/s/e/notoemoji/latest/1f44d/512.gif',
    '🎉': 'https://fonts.gstatic.com/s/e/notoemoji/latest/1f389/512.gif',
    '🥳': 'https://fonts.gstatic.com/s/e/notoemoji/latest/1f973/512.gif',
    '😘': 'https://fonts.gstatic.com/s/e/notoemoji/latest/1f618/512.gif',
    '💯': 'https://fonts.gstatic.com/s/e/notoemoji/latest/1f4af/512.gif',
    '🤩': 'https://fonts.gstatic.com/s/e/notoemoji/latest/1f929/512.gif',
    '😮': 'https://fonts.gstatic.com/s/e/notoemoji/latest/1f62e/512.gif',
    '🙌': 'https://fonts.gstatic.com/s/e/notoemoji/latest/1f64c/512.gif',
    '💖': 'https://fonts.gstatic.com/s/e/notoemoji/latest/1f496/512.gif',
    '🌹': 'https://fonts.gstatic.com/s/e/notoemoji/latest/1f339/512.gif',
    '🦋': 'https://fonts.gstatic.com/s/e/notoemoji/latest/1f98b/512.gif',
  };
  final Map<String, Timer> seatEmojiTimers = {};
  Timer? roomGiftAnimationTimer;
  Map<String, dynamic>? latestRoomGift;
  bool showRoomGiftAnimation = false;
  int currentCapacity = 20;
  Color roomThemeColor = const Color(0xFF6C3483);
  Color roomAccentColor = const Color(0xFFFFD700);
  bool neonRoomFrame = true;
  bool roomDecorationsOn = true;
  String? roomThemeImageUrl;
  Timer? roomThemeRefreshTimer;
  bool uploadingRoomTheme = false;
  static const List<String> roomThemePresets = [
    'https://images.unsplash.com/photo-1500530855697-b586d89ba3ee?w=1200',
    'https://images.unsplash.com/photo-1470770841072-f978cf4d019e?w=1200',
    'https://images.unsplash.com/photo-1518837695005-2083093ee35b?w=1200',
    'https://images.unsplash.com/photo-1519608487953-e999c86e7455?w=1200',
    'https://images.unsplash.com/photo-1470252649378-9c29740c9fa8?w=1200',
    'https://images.unsplash.com/photo-1507525428034-b723cf961d3e?w=1200',
  ];
  bool backgroundMusicOn = false;
  bool roomSoundOff = false;
  bool showChatMessages = true;
  bool chatPanelOpen = false;
  bool roomPeoplePanelOpen = false;
  bool roomAdminTabSelected = false;
  final DateTime chatJoinedAt = DateTime.now().toUtc();

  @override
  void initState() {
    super.initState();
    currentCapacity = widget.capacity;
    _loadSeats();
    _loadRoomParticipants();
    _sendPresenceHeartbeat();
    presenceHeartbeatTimer = Timer.periodic(const Duration(seconds: 10), (_) => _sendPresenceHeartbeat());
    _loadRoomTheme();
    roomThemeRefreshTimer = Timer.periodic(const Duration(seconds: 5), (_) => _loadRoomTheme());
    _loadRoomPermission();
    _loadRoomAdmins();
    _loadPendingSeatRequests();
    _loadMicControls();
    micChannel = Supabase.instance.client
        .channel('room-mic-controls-${widget.roomId}')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'room_mic_controls',
          filter: PostgresChangeFilter(type: PostgresChangeFilterType.eq, column: 'room_id', value: widget.roomId),
          callback: (payload) {
            _loadMicControls();
            final changedUser = payload.newRecord['user_id']?.toString();
            if (changedUser == Supabase.instance.client.auth.currentUser?.id) {
              final isNowMuted = payload.newRecord['is_muted'] == true;
              if (mounted && isNowMuted && !forceMuted) {
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Your microphone was muted by the Host or Room Admin.')));
              } else if (mounted && !isNowMuted && forceMuted) {
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Host or Room Admin allowed your microphone again.')));
              }
              if (mounted) setState(() => forceMuted = isNowMuted);
            }
          },
        ).subscribe();
    _loadMessages();
    chatChannel = Supabase.instance.client
        .channel('room-chat-${widget.roomId}')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'room_messages',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'room_id',
            value: widget.roomId,
          ),
          callback: (_) => _loadMessages(),
        )
        .subscribe();
    final signedInUserId = Supabase.instance.client.auth.currentUser?.id;
    if (signedInUserId != null) {
      privateMessageChannel = Supabase.instance.client
          .channel('private-room-messages-$signedInUserId-${widget.roomId}')
          .onPostgresChanges(
            event: PostgresChangeEvent.insert,
            schema: 'public',
            table: 'private_room_messages',
            filter: PostgresChangeFilter(type: PostgresChangeFilterType.eq, column: 'recipient_id', value: signedInUserId),
            callback: (payload) {
              if (!mounted || payload.newRecord['room_id']?.toString() != widget.roomId) return;
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('You received a private ID message.')));
            },
          ).subscribe();
    }
    emojiChannel = Supabase.instance.client
        .channel('room-emojis-${widget.roomId}')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'room_emoji_reactions',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'room_id',
            value: widget.roomId,
          ),
          callback: _handleSeatEmojiEvent,
        )
        .subscribe();
    giftChannel = Supabase.instance.client
        .channel('room-gifts-${widget.roomId}')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'gift_transactions',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'room_id',
            value: widget.roomId,
          ),
          callback: _handleRoomGiftEvent,
        )
        .subscribe();
    cpGiftChannel = Supabase.instance.client
        .channel('room-cp-gift-requests-${widget.roomId}')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'cp_gift_requests',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'room_id',
            value: widget.roomId,
          ),
          callback: _handleCpGiftRequestEvent,
        )
        .subscribe();
    presenceChannel = Supabase.instance.client
        .channel('room-presence-${widget.roomId}')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'room_presence',
          callback: (_) => _loadRoomParticipants(),
        )
        .subscribe();
    // DELETE change events are not reliably filterable by room_id in Supabase Realtime.
    // Listen for seat changes and reload only this room's rows.
    seatChannel = Supabase.instance.client
        .channel('room-seats-${widget.roomId}')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'room_seats',
          callback: (_) => _loadSeats(),
        )
        .subscribe();
    // Fallback refresh keeps seats current even if a Realtime event is missed.
    seatRefreshTimer = Timer.periodic(const Duration(seconds: 3), (_) {
      if (mounted && !loadingSeats && !changingSeat) {
        _loadSeats();
        _loadRoomParticipants();
        _loadMicControls();
        if (Supabase.instance.client.auth.currentUser?.id == widget.hostId || isRoomAdmin) _loadPendingSeatRequests();
      }
    });
  }

  @override
  void dispose() {
    roomThemeRefreshTimer?.cancel();
    seatRefreshTimer?.cancel();
    if (presenceChannel != null) {
      Supabase.instance.client.removeChannel(presenceChannel!);
    }
    presenceHeartbeatTimer?.cancel();
    comboSendTimer?.cancel();
    roomGiftAnimationTimer?.cancel();
    for (final timer in seatEmojiTimers.values) { timer.cancel(); }
    if (privateMessageChannel != null) {
      Supabase.instance.client.removeChannel(privateMessageChannel!);
    }
    if (micChannel != null) {
      Supabase.instance.client.removeChannel(micChannel!);
    }
    if (emojiChannel != null) {
      Supabase.instance.client.removeChannel(emojiChannel!);
    }
    if (giftChannel != null) {
      Supabase.instance.client.removeChannel(giftChannel!);
    }
    if (cpGiftChannel != null) {
      Supabase.instance.client.removeChannel(cpGiftChannel!);
    }
    chatController.dispose();
    if (seatChannel != null) {
      Supabase.instance.client.removeChannel(seatChannel!);
    }
    if (chatChannel != null) {
      Supabase.instance.client.removeChannel(chatChannel!);
    }
    super.dispose();
  }

  Future<void> _loadMicControls() async {
    try {
      final rows = await Supabase.instance.client
          .from('room_mic_controls')
          .select('user_id, is_muted')
          .eq('room_id', widget.roomId);
      if (!mounted) return;
      final statuses = <String, bool>{};
      for (final row in rows) {
        statuses[row['user_id'].toString()] = row['is_muted'] == true;
      }
      final myId = Supabase.instance.client.auth.currentUser?.id;
      setState(() {
        micMutedUsers
          ..clear()
          ..addAll(statuses);
        forceMuted = myId != null && (statuses[myId] ?? false);
      });
    } catch (_) {}
  }

  Future<void> _setUserMic(String userId, bool shouldMute) async {
    try {
      await Supabase.instance.client.rpc('jimy_set_user_mic', params: {
        'p_room_id': widget.roomId,
        'p_user_id': userId,
        'p_is_muted': shouldMute,
      });
      await _loadMicControls();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(shouldMute ? 'User microphone muted.' : 'User microphone unmuted.')));
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Mic control failed: $error')));
    }
  }

  Future<void> _loadRoomParticipants() async {
    try {
      final rows = await Supabase.instance.client
          .from('room_presence')
          .select('user_id')
          .eq('room_id', widget.roomId)
          .gte('last_seen_at', DateTime.now().toUtc().subtract(const Duration(seconds: 30)).toIso8601String());
      if (!mounted) return;
      final ids = rows.map<String>((row) => row['user_id'].toString()).toList();
      setState(() => onlineRoomUsers = ids);
    } catch (_) {
      // Presence list is supplementary; keep the room and seats usable.
    }
  }

  Future<void> _sendPresenceHeartbeat() async {
    final userId = Supabase.instance.client.auth.currentUser?.id;
    if (userId == null || !mounted) return;
    try {
      await Supabase.instance.client.rpc(
        'jimy_room_presence_heartbeat',
        params: {'p_room_id': widget.roomId},
      );
      await _loadRoomParticipants();
    } catch (error) {
      // A temporary network failure is expected to recover on the next heartbeat.
    }
  }

  Future<void> _leaveRoom() async {
    if (changingSeat) return;
    final userId = Supabase.instance.client.auth.currentUser?.id;
    if (userId == null) return;
    setState(() {
      changingSeat = true;
      occupants.removeWhere((seat, occupantId) => occupantId == userId);
    });
    try {
      await Supabase.instance.client
          .from('room_seats')
          .delete()
          .eq('room_id', widget.roomId)
          .eq('user_id', userId);
      // Remove the user from the online viewer list immediately too.
      await Supabase.instance.client
          .from('room_presence')
          .delete()
          .eq('room_id', widget.roomId)
          .eq('user_id', userId);
      // Confirm the seat is gone before closing this room screen.
      await _loadSeats();
      if (!mounted) return;
      Navigator.of(context).pop();
    } catch (error) {
      if (!mounted) return;
      await _loadSeats();
      if (!mounted) return;
      setState(() => changingSeat = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not leave room: $error')),
      );
    }
  }

  Future<void> _loadMessages() async {
    try {
      final rows = await Supabase.instance.client
          .from('room_messages').select('id, sender_id, message, created_at')
          .eq('room_id', widget.roomId).gte('created_at', chatJoinedAt.toIso8601String())
          .order('created_at', ascending: true).limit(100);
      if (!mounted) return;
      setState(() => messages = [
        {'id': 'welcome-${chatJoinedAt.microsecondsSinceEpoch}', 'sender_id': '', 'message': '🎉 Welcome to JIMY LIVE ❤️', 'is_welcome': true},
        ...List<Map<String, dynamic>>.from(rows),
      ]);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Chat could not be loaded: $error')),
      );
    }
  }

  Future<void> _sendMessage() async {
    final user = Supabase.instance.client.auth.currentUser;
    final message = chatController.text.trim();
    if (user == null || message.isEmpty || sendingMessage) return;
    if (message.length > 500) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Message cannot exceed 500 characters.')),
      );
      return;
    }
    setState(() => sendingMessage = true);
    try {
      await Supabase.instance.client.from('room_messages').insert({
        'room_id': widget.roomId,
        'sender_id': user.id,
        'message': message,
      });
      chatController.clear();
      await _loadMessages();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Message could not be sent: $error')),
      );
    } finally {
      if (mounted) setState(() => sendingMessage = false);
    }
  }

  Future<void> _loadRoomPermission() async {
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null || user.id == widget.hostId) return;
    try {
      final row = await Supabase.instance.client
          .from('room_admins')
          .select('user_id')
          .eq('room_id', widget.roomId)
          .eq('user_id', user.id)
          .maybeSingle();
      if (!mounted) return;
      setState(() => isRoomAdmin = row != null);
    } catch (_) {
      if (!mounted) return;
      setState(() => isRoomAdmin = false);
    }
  }

  Future<void> _loadRoomAdmins() async {
    if (Supabase.instance.client.auth.currentUser?.id != widget.hostId) return;
    setState(() => loadingRoomAdmins = true);
    try {
      final rows = await Supabase.instance.client.from('room_admins').select('user_id').eq('room_id', widget.roomId);
      if (!mounted) return;
      setState(() {
        roomAdminIds = rows.map((row) => row['user_id'].toString()).toSet();
        loadingRoomAdmins = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => loadingRoomAdmins = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Room admins could not be loaded: $error')));
    }
  }

  Future<void> _setRoomAdmin(String userId, bool makeAdmin) async {
    try {
      await Supabase.instance.client.rpc('jimy_manage_room_admin', params: {
        'p_room_id': widget.roomId,
        'p_user_id': userId,
        'p_make_admin': makeAdmin,
      });
      await _loadRoomAdmins();
      await _loadRoomPermission();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(makeAdmin ? 'Room Admin appointed.' : 'Room Admin removed.')));
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Room Admin update failed: $error')));
    }
  }

  Future<void> _loadRoomTheme() async {
    try {
      final row = await Supabase.instance.client.from('rooms').select('theme_image_url').eq('id', widget.roomId).maybeSingle();
      if (!mounted) return;
      setState(() => roomThemeImageUrl = row?['theme_image_url']?.toString());
    } catch (_) {}
  }

  Future<void> _saveRoomTheme(String? imageUrl) async {
    try {
      await Supabase.instance.client.rpc('jimy_set_room_theme', params: {
        'p_room_id': widget.roomId,
        'p_image_url': imageUrl,
      });
      if (!mounted) return;
      setState(() => roomThemeImageUrl = imageUrl);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Room picture theme updated for everyone.')));
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Theme update failed: $error')));
    }
  }

  Future<void> _pickRoomThemeFromGallery() async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(source: ImageSource.gallery, imageQuality: 85, maxWidth: 1800);
    if (picked == null) return;
    setState(() => uploadingRoomTheme = true);
    try {
      final bytes = await picked.readAsBytes();
      final ext = picked.name.contains('.') ? picked.name.split('.').last.toLowerCase() : 'jpg';
      final path = '${widget.roomId}/${DateTime.now().millisecondsSinceEpoch}.$ext';
      await Supabase.instance.client.storage.from('room-themes').uploadBinary(
        path, bytes,
        fileOptions: FileOptions(contentType: ext == 'png' ? 'image/png' : 'image/jpeg', upsert: true),
      );
      final url = Supabase.instance.client.storage.from('room-themes').getPublicUrl(path);
      await _saveRoomTheme(url);
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Picture upload failed: $error')));
    } finally {
      if (mounted) setState(() => uploadingRoomTheme = false);
    }
  }

  Future<void> _chooseRoomThemePicture() async {
    await showModalBottomSheet<void>(
      context: context, isScrollControlled: true, showDragHandle: true,
      builder: (sheetContext) => SafeArea(child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Choose room picture', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          SizedBox(height: 190, child: GridView.builder(
            itemCount: roomThemePresets.length, gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 3, crossAxisSpacing: 8, mainAxisSpacing: 8),
            itemBuilder: (context, index) => InkWell(
              onTap: () { Navigator.pop(sheetContext); _saveRoomTheme(roomThemePresets[index]); },
              child: ClipRRect(borderRadius: BorderRadius.circular(10), child: Image.network(roomThemePresets[index], fit: BoxFit.cover, errorBuilder: (_, __, ___) => const ColoredBox(color: Colors.black12, child: Icon(Icons.image_not_supported)))),
            ),
          )),
          const SizedBox(height: 10),
          SizedBox(width: double.infinity, child: OutlinedButton.icon(
            onPressed: uploadingRoomTheme ? null : () { Navigator.pop(sheetContext); _pickRoomThemeFromGallery(); },
            icon: const Icon(Icons.photo_library), label: Text(uploadingRoomTheme ? 'Uploading...' : 'Upload from phone gallery'),
          )),
          if (roomThemeImageUrl != null) TextButton.icon(onPressed: () { Navigator.pop(sheetContext); _saveRoomTheme(null); }, icon: const Icon(Icons.format_color_fill), label: const Text('Remove picture')),
        ]),
      )),
    );
  }


  Future<void> _changeRoomCapacity(int capacity) async {
    if (Supabase.instance.client.auth.currentUser?.id != widget.hostId) return;
    if (occupants.keys.any((seatNumber) => seatNumber > capacity)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Seat $capacity se upar occupied hai. Pehle un seats ko free karain.')),
      );
      return;
    }
    try {
      await Supabase.instance.client
          .from('rooms')
          .update({'capacity': capacity})
          .eq('id', widget.roomId);
      final updatedRoom = await Supabase.instance.client
          .from('rooms')
          .select('capacity')
          .eq('id', widget.roomId)
          .maybeSingle();
      if (updatedRoom == null || (updatedRoom['capacity'] as num?)?.toInt() != capacity) {
        throw Exception('Room capacity was not saved. Please apply the room capacity RLS migration in Supabase SQL Editor.');
      }
      final savedCapacity = (updatedRoom['capacity'] as num).toInt();
      if (!mounted) return;
      setState(() => currentCapacity = savedCapacity);
      await _loadSeats();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Room seats updated to $savedCapacity.')));
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Seat quantity update failed: $error')));
    }
  }

  Future<void> _showRoomManagement() async {
    if (Supabase.instance.client.auth.currentUser?.id != widget.hostId && !isRoomAdmin) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) {
          Widget optionButton({
            required IconData icon,
            required String label,
            required VoidCallback onTap,
            bool active = false,
          }) {
            return InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(14),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 12),
                decoration: BoxDecoration(
                  color: active ? Theme.of(context).colorScheme.primaryContainer : Theme.of(context).colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: active ? Theme.of(context).colorScheme.primary : Colors.transparent),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icon, size: 25),
                    const SizedBox(height: 7),
                    Text(label, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
                  ],
                ),
              ),
            );
          }

          final isHost = Supabase.instance.client.auth.currentUser?.id == widget.hostId;
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Room Management', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 14),
                    GridView.count(
                      crossAxisCount: MediaQuery.of(context).size.width >= 520 ? 4 : 3,
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      mainAxisSpacing: 10,
                      crossAxisSpacing: 10,
                      childAspectRatio: 1.12,
                      children: [
                        if (isHost)
                          optionButton(
                            icon: Icons.event_seat,
                            label: 'Seats Quantity',
                            onTap: () async {
                              final selected = await showDialog<int>(
                                context: context,
                                builder: (dialogContext) => AlertDialog(
                                  title: const Text('Total seats (Host included)'),
                                  content: DropdownButtonFormField<int>(
                                    value: currentCapacity,
                                    items: [10, 12, 17, 20].map((count) => DropdownMenuItem(value: count, child: Text('$count Seats'))).toList(),
                                    onChanged: (value) => Navigator.pop(dialogContext, value),
                                  ),
                                  actions: [TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancel'))],
                                ),
                              );
                              if (selected != null) {
                                await _changeRoomCapacity(selected);
                                if (mounted) setSheetState(() {});
                              }
                            },
                          ),
                        optionButton(
                          icon: Icons.wallpaper,
                          label: 'Room Theme',
                          onTap: isHost ? () { Navigator.pop(sheetContext); _chooseRoomThemePicture(); } : () {},
                          active: roomThemeImageUrl != null,
                        ),
                        optionButton(
                          icon: Icons.palette,
                          label: 'VIP Frame Colour',
                          onTap: () async {
                            const colours = [Color(0xFFFFD700), Color(0xFF00E5FF), Color(0xFFFF4081), Color(0xFFB388FF), Color(0xFF69F0AE), Color(0xFFFFFFFF)];
                            final selected = await showDialog<Color>(context: context, builder: (dialogContext) => AlertDialog(
                              title: const Text('Choose decoration colour'),
                              content: Wrap(spacing: 12, runSpacing: 12, children: colours.map((colour) => InkWell(
                                onTap: () => Navigator.pop(dialogContext, colour),
                                child: CircleAvatar(radius: 22, backgroundColor: colour, child: roomAccentColor == colour ? const Icon(Icons.check, color: Colors.black) : null),
                              )).toList()),
                            ));
                            if (selected != null) { setState(() => roomAccentColor = selected); setSheetState(() {}); }
                          },
                          active: true,
                        ),
                        optionButton(
                          icon: neonRoomFrame ? Icons.light_mode : Icons.light_mode_outlined,
                          label: neonRoomFrame ? 'Neon Frame On' : 'Neon Frame Off',
                          onTap: () { setState(() => neonRoomFrame = !neonRoomFrame); setSheetState(() {}); },
                          active: neonRoomFrame,
                        ),
                        optionButton(
                          icon: roomDecorationsOn ? Icons.auto_awesome : Icons.star_border,
                          label: roomDecorationsOn ? 'Decorations On' : 'Decorations Off',
                          onTap: () { setState(() => roomDecorationsOn = !roomDecorationsOn); setSheetState(() {}); },
                          active: roomDecorationsOn,
                        ),
                        optionButton(
                          icon: backgroundMusicOn ? Icons.music_note : Icons.music_off,
                          label: backgroundMusicOn ? 'Music On' : 'Background Music',
                          onTap: () { setState(() => backgroundMusicOn = !backgroundMusicOn); setSheetState(() {}); },
                          active: backgroundMusicOn,
                        ),
                        optionButton(
                          icon: roomSoundOff ? Icons.volume_off : Icons.volume_up,
                          label: roomSoundOff ? 'Room Sound Off' : 'Room Sound On',
                          onTap: () { setState(() { roomSoundOff = !roomSoundOff; muted = roomSoundOff; }); setSheetState(() {}); },
                          active: roomSoundOff,
                        ),
                        optionButton(
                          icon: showChatMessages ? Icons.chat : Icons.chat_bubble_outline,
                          label: showChatMessages ? 'Hide Messages' : 'Show Messages',
                          onTap: () { setState(() => showChatMessages = !showChatMessages); setSheetState(() {}); },
                          active: showChatMessages,
                        ),
                        optionButton(
                          icon: Icons.pending_actions,
                          label: 'Seat Requests (${pendingSeatRequests.length})',
                          onTap: () { Navigator.pop(sheetContext); _showPendingSeatRequests(); },
                        ),
                        optionButton(
                          icon: Icons.badge_outlined,
                          label: 'ID Message',
                          onTap: () { Navigator.pop(sheetContext); _showIdMessageInfo(); },
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
  Future<void> _showIdMessageInfo() async {
    final idController = TextEditingController();
    final messageController = TextEditingController();
    final result = await showDialog<List<String>>(context: context, builder: (dialogContext) => AlertDialog(
      title: const Text('Send ID Message'),
      content: SizedBox(width: 360, child: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: idController, decoration: const InputDecoration(labelText: 'Receiver User ID')),
        const SizedBox(height: 8),
        TextField(controller: messageController, maxLines: 3, maxLength: 500, decoration: const InputDecoration(labelText: 'Message')),
      ])),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancel')),
        FilledButton(onPressed: () {
          if (idController.text.trim().isEmpty || messageController.text.trim().isEmpty) return;
          Navigator.pop(dialogContext, [idController.text.trim(), messageController.text.trim()]);
        }, child: const Text('Send')),
      ],
    ));
    if (result == null) { idController.dispose(); messageController.dispose(); return; }
    final sender = Supabase.instance.client.auth.currentUser;
    try {
      await Supabase.instance.client.from('private_room_messages').insert({
        'room_id': widget.roomId, 'sender_id': sender!.id,
        'recipient_id': result[0], 'message': result[1],
      });
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Private ID message sent.')));
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('ID message failed: $error')));
    } finally {
      idController.dispose(); messageController.dispose();
    }
  }

  Future<void> _showRoomAdminManager() async {
    await _loadRoomAdmins();
    if (!mounted) return;
    final candidates = occupants.values.where((id) => id != widget.hostId).toSet().toList();
    if (candidates.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No other users are seated yet. Ask a user to take a seat first.')));
      return;
    }
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Manage Room Admins'),
          content: SizedBox(
            width: double.maxFinite,
            child: ListView(
              shrinkWrap: true,
              children: candidates.map((userId) {
                final isAdmin = roomAdminIds.contains(userId);
                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('User ${userId.substring(0, userId.length > 8 ? 8 : userId.length)}'),
                  subtitle: Text(isAdmin ? 'Room Admin' : 'Normal user'),
                  trailing: TextButton(
                    onPressed: () async {
                      await _setRoomAdmin(userId, !isAdmin);
                      if (mounted) setDialogState(() {});
                    },
                    child: Text(isAdmin ? 'Remove' : 'Make Admin'),
                  ),
                );
              }).toList(),
            ),
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Close'))],
        ),
      ),
    );
  }

  Future<void> _loadSeats() async {
    try {
      final rows = await Supabase.instance.client
          .from('room_seats')
          .select('user_id, seat_number')
          .eq('room_id', widget.roomId);
      final lockRows = await Supabase.instance.client
          .from('room_seat_locks')
          .select('seat_number')
          .eq('room_id', widget.roomId);
      final roomRow = await Supabase.instance.client.from('rooms').select('capacity').eq('id', widget.roomId).maybeSingle();
      if (!mounted) return;
      final latestCapacity = (roomRow?['capacity'] as num?)?.toInt() ?? currentCapacity;
      final next = <int, String>{};
      for (final row in rows) {
        final number = (row['seat_number'] as num).toInt();
        next[number] = row['user_id'].toString();
      }
      final nextLocked = lockRows.map((row) => (row['seat_number'] as num).toInt()).toSet();
      setState(() {
        occupants = next;
        lockedSeats = nextLocked;
        currentCapacity = [10, 12, 17, 20].contains(latestCapacity) ? latestCapacity : currentCapacity;
        loadingSeats = false;
      });
      await _loadRoomDiamonds();
    } catch (error) {
      if (!mounted) return;
      setState(() => loadingSeats = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Seats could not be loaded: $error')),
      );
    }
  }

  Future<void> _loadRoomGiftCoins() async {
    try {
      final rows = await Supabase.instance.client.from('gift_transactions').select('coins_spent').eq('room_id', widget.roomId);
      if (!mounted) return;
      var total = 0;
      for (final row in rows) { total += (row['coins_spent'] as num?)?.toInt() ?? 0; }
      setState(() => totalRoomGiftCoins = total);
    } catch (_) {}
  }

  Future<void> _loadRoomDiamonds() async {
    try {
      final rows = await Supabase.instance.client
          .from('gift_transactions')
          .select('receiver_id, host_diamonds')
          .eq('room_id', widget.roomId);
      if (!mounted) return;
      final totals = <String, int>{};
      for (final row in rows) {
        final receiverId = row['receiver_id']?.toString();
        if (receiverId == null) continue;
        totals[receiverId] = (totals[receiverId] ?? 0) +
            ((row['host_diamonds'] as num?)?.toInt() ?? 0);
      }
      setState(() => roomDiamondsReceived = totals);
    } catch (_) {
      // Keep seat display working if gift totals are not readable.
    }
  }

  Future<void> _loadPendingSeatRequests() async {
    if (Supabase.instance.client.auth.currentUser?.id != widget.hostId && !isRoomAdmin) return;
    try {
      final rows = await Supabase.instance.client
          .from('room_seat_requests')
          .select('id, user_id, seat_number, created_at')
          .eq('room_id', widget.roomId)
          .eq('status', 'pending')
          .order('created_at');
      if (!mounted) return;
      setState(() => pendingSeatRequests = List<Map<String, dynamic>>.from(rows));
    } catch (_) {}
  }

  Future<void> _applyForSeat(int seatNumber) async {
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) return;
    if (seatNumber == 1 && user.id != widget.hostId && !isRoomAdmin) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Seat 1 is reserved for Host or Room Admin.')));
      return;
    }
    if (occupants.containsKey(seatNumber)) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('This seat is occupied.')));
      return;
    }
    try {
      await Supabase.instance.client.rpc('jimy_apply_for_seat', params: {
        'p_room_id': widget.roomId,
        'p_seat_number': seatNumber,
      });
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Seat $seatNumber request sent. Please wait for approval.')));
      await _loadPendingSeatRequests();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Seat request failed: $error')));
    }
  }

  Future<void> _reviewSeatRequest(String requestId, bool approve) async {
    try {
      await Supabase.instance.client.rpc('jimy_review_seat_request', params: {
        'p_request_id': requestId,
        'p_approve': approve,
      });
      await _loadPendingSeatRequests();
      await _loadSeats();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(approve ? 'Seat request approved.' : 'Seat request rejected.')));
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not review request: $error')));
    }
  }

  Future<void> _showPendingSeatRequests() async {
    await _loadPendingSeatRequests();
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Pending Seat Requests'),
          content: SizedBox(
            width: double.maxFinite,
            child: pendingSeatRequests.isEmpty
                ? const Text('No pending requests.')
                : ListView(
                    shrinkWrap: true,
                    children: pendingSeatRequests.map((request) {
                      final userId = request['user_id'].toString();
                      final seat = request['seat_number'];
                      return ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text('User ${userId.substring(0, userId.length > 8 ? 8 : userId.length)}'),
                        subtitle: Text('Seat $seat'),
                        trailing: Wrap(
                          spacing: 0,
                          children: [
                            IconButton(
                              tooltip: 'Accept',
                              icon: const Icon(Icons.check_circle, color: Colors.green),
                              onPressed: () async {
                                await _reviewSeatRequest(request['id'].toString(), true);
                                if (mounted) setDialogState(() {});
                              },
                            ),
                            IconButton(
                              tooltip: 'Reject',
                              icon: const Icon(Icons.cancel, color: Colors.red),
                              onPressed: () async {
                                await _reviewSeatRequest(request['id'].toString(), false);
                                if (mounted) setDialogState(() {});
                              },
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                  ),
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Close'))],
        ),
      ),
    );
  }

  Future<void> _setSeatLock(int seatNumber, bool locked) async {
    if (Supabase.instance.client.auth.currentUser?.id != widget.hostId && !isRoomAdmin) return;
    try {
      await Supabase.instance.client.rpc('jimy_set_seat_lock', params: {
        'p_room_id': widget.roomId,
        'p_seat_number': seatNumber,
        'p_locked': locked,
      });
      await _loadSeats();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(locked ? 'Seat $seatNumber locked.' : 'Seat $seatNumber unlocked.'),
      ));
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Seat lock update failed: $error')));
    }
  }

  Future<void> _freeRoomSeat(int seatNumber) async {
    if (Supabase.instance.client.auth.currentUser?.id != widget.hostId && !isRoomAdmin) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Free Seat $seatNumber?'),
        content: const Text('This will remove the current user from this seat.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Free Seat')),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await Supabase.instance.client.rpc('jimy_free_room_seat', params: {
        'p_room_id': widget.roomId,
        'p_seat_number': seatNumber,
      });
      await _loadSeats();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Seat $seatNumber is now free.')));
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not free seat: $error')));
    }
  }

  Future<void> _takeSeat(int seatNumber) async {
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) return;
    if (lockedSeats.contains(seatNumber)) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('This seat is locked by the host or room admin.')));
      return;
    }
    if (user.id != widget.hostId && !isRoomAdmin) {
      await _applyForSeat(seatNumber);
      return;
    }
    if (seatNumber == 1 && user.id != widget.hostId && !isRoomAdmin) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Only the host or a room admin can select Seat 1.')),
      );
      return;
    }
    final currentOccupant = occupants[seatNumber];
    if (currentOccupant != null && currentOccupant != user.id) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('This seat is already occupied. Please choose an empty seat.')),
      );
      return;
    }
    if (changingSeat) return;
    setState(() => changingSeat = true);
    try {
      await Supabase.instance.client.rpc('jimy_take_room_seat', params: {
        'p_room_id': widget.roomId,
        'p_seat_number': seatNumber,
      });
      await _loadSeats();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('You selected seat $seatNumber.')),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Seat selection failed: $error')),
      );
      await _loadSeats();
    } finally {
      if (mounted) setState(() => changingSeat = false);
    }
  }

  Future<void> _showRoomCpRequest() async {
    final currentUserId = Supabase.instance.client.auth.currentUser?.id;
    if (currentUserId == null) return;
    final recipients = occupants.entries
        .where((entry) => entry.value != currentUserId)
        .toList()
      ..sort((a, b) => a.key.compareTo(b.key));
    if (recipients.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('CP request ke liye doosri occupied seat zaroori hai.')));
      return;
    }
    final selected = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Padding(padding: EdgeInsets.all(16), child: Text('Choose CP Partner', style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold))),
          ...recipients.map((entry) => ListTile(
            leading: const Icon(Icons.favorite, color: Color(0xFFE879B9)),
            title: Text('Seat ${entry.key}'),
            subtitle: Text('User ${entry.value.substring(0, entry.value.length > 8 ? 8 : entry.value.length)}'),
            onTap: () => Navigator.pop(sheetContext, entry.value),
          )),
        ],
      )),
    );
    if (selected == null || !mounted) return;
    try {
      await Supabase.instance.client.rpc('jimy_cp_send_request', params: {'p_partner_id': selected});
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('CP request sent! Partner can accept or reject it from Me > CP.')));
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('CP request failed: $error')));
    }
  }

  Future<void> _showRoomGiftPanel() async {
    final currentUserId = Supabase.instance.client.auth.currentUser?.id;
    if (currentUserId == null) return;
    final recipients = occupants.entries
        .where((entry) => entry.value != currentUserId)
        .toList()
      ..sort((a, b) => a.key.compareTo(b.key));
    if (recipients.isEmpty) {
      await _showGiftCatalogue(null);
      return;
    }
    final selectedReceiver = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Choose a Recipient', style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              ...recipients.map((entry) => ListTile(
                leading: CircleAvatar(
                  backgroundColor: entry.value == widget.hostId ? const Color(0xFF8E44AD) : Colors.orange,
                  child: Icon(entry.value == widget.hostId ? Icons.star : Icons.person, color: Colors.white),
                ),
                title: Text(entry.value == widget.hostId ? 'Host · Seat ${entry.key}' : 'Seat ${entry.key} · User ${entry.value.substring(0, entry.value.length > 6 ? 6 : entry.value.length)}'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.pop(sheetContext, entry.value),
              )),
            ],
          ),
        ),
      ),
    );
    if (selectedReceiver == null || !mounted) return;
    await _showGiftCatalogue(selectedReceiver);
  }

  Future<void> _showGiftCatalogue(String? receiverId) async {
    try {
      final rows = await Supabase.instance.client
          .from('gift_catalog')
          .select('id, name, emoji, coin_price, is_lucky, gift_group')
          .eq('is_active', true)
          .order('coin_price');
      if (!mounted) return;
      final gifts = List<Map<String, dynamic>>.from(rows);
      if (gifts.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No gifts are available right now.')),
        );
        return;
      }
      const groups = ['Events', 'Gift', 'Lucky', 'Lucky Draw', 'CP', 'Friend', 'Country', 'Celebrity'];
      String selectedGroup = 'Gift';
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (sheetContext) => StatefulBuilder(
          builder: (context, setSheetState) {
            final filteredGifts = gifts.where((gift) {
              final group = (gift['gift_group'] ?? (gift['is_lucky'] == true ? 'Lucky' : 'Gift')).toString();
              return group == selectedGroup;
            }).toList();
            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 20),
                child: SizedBox(
                  height: MediaQuery.of(context).size.height * 0.62,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Center(child: Text('Send a Gift', style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold))),
                      const SizedBox(height: 12),
                      SizedBox(
                        height: 42,
                        child: ListView(
                          scrollDirection: Axis.horizontal,
                          children: groups.map((group) => Padding(
                            padding: const EdgeInsets.only(right: 7),
                            child: ChoiceChip(
                              label: Text(group),
                              selected: selectedGroup == group,
                              onSelected: (_) => setSheetState(() { selectedGroup = group; }),
                            ),
                          )).toList(),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Expanded(
                        child: filteredGifts.isEmpty
                            ? Center(child: Text('No $selectedGroup gifts available yet.', style: const TextStyle(color: Colors.black54)))
                            : GridView.builder(
                                itemCount: filteredGifts.length,
                                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                                  crossAxisCount: 4,
                                  mainAxisSpacing: 8,
                                  crossAxisSpacing: 8,
                                  childAspectRatio: 0.78,
                                ),
                                itemBuilder: (context, index) {
                                  final gift = filteredGifts[index];
                                  final price = (gift['coin_price'] as num).toInt();
                                  final lucky = gift['is_lucky'] == true;
                                  return Card(
                                    margin: EdgeInsets.zero,
                                    child: InkWell(
                                      borderRadius: BorderRadius.circular(12),
                                      onTap: () {
                                        Navigator.pop(sheetContext);
                                        if (!mounted) return;
                                        if (receiverId == null) {
                                          _showRoomGiftPanel();
                                          return;
                                        }
                                        setState(() {
                                          activeComboGift = Map<String, dynamic>.from(gift);
                                          activeComboReceiver = receiverId;
                                          comboCount = 0;
                                        });
                                      },
                                      child: Padding(
                                        padding: const EdgeInsets.all(5),
                                        child: Column(
                                          mainAxisAlignment: MainAxisAlignment.center,
                                          children: [
                                            Text((gift['emoji'] ?? '🎁').toString(), style: const TextStyle(fontSize: 29)),
                                            const SizedBox(height: 3),
                                            Text('$price coins', style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF873E9B))),
                                            const SizedBox(height: 3),
                                            Text((gift['name'] ?? 'Gift').toString(), maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 10)),
                                            if (lucky) const Text('Lucky', style: TextStyle(fontSize: 9, color: Color(0xFF873E9B))),
                                          ],
                                        ),
                                      ),
                                    ),
                                  );
                                },
                              ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gift catalogue could not be loaded: $error')),
      );
    }
  }

  void _startComboSend() {
    if (activeComboGift == null || activeComboReceiver == null) return;
    comboSendTimer?.cancel();
    _sendComboGiftOnce();
    comboSendTimer = Timer(const Duration(seconds: 3), () {
      comboSendTimer = null;
      if (!mounted) return;
      setState(() {
        activeComboGift = null;
        activeComboReceiver = null;
      });
    });
  }

  Future<void> _sendComboGiftOnce() async {
    if (comboRequestInFlight || activeComboGift == null || activeComboReceiver == null) return;
    comboRequestInFlight = true;
    final gift = Map<String, dynamic>.from(activeComboGift!);
    final receiverId = activeComboReceiver!;
    try {
      final isCpGift = (gift['gift_group'] ?? '').toString().toUpperCase() == 'CP';
      if (isCpGift) {
        await Supabase.instance.client.rpc('jimy_cp_request_gift', params: {
          'p_room_id': widget.roomId,
          'p_receiver_id': receiverId,
          'p_gift_id': gift['id'].toString(),
        });
        if (!mounted) return;
        setState(() => comboCount++);
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            duration: const Duration(seconds: 3),
            content: Text('${gift['emoji'] ?? '💗'} ${gift['name']} CP gift sent! Coins deducted now. Receiver has 24 hours to respond.'),
          ),
        );
      } else {
        final result = await Supabase.instance.client.rpc('jimy_send_gift', params: {
          'p_room_id': widget.roomId,
          'p_receiver_id': receiverId,
          'p_gift_id': gift['id'].toString(),
        });
        if (!mounted) return;
        final row = (result as List).first as Map;
        setState(() => comboCount++);
        final spent = (row['coins_spent'] as num).toInt();
        final hostEarned = (row['host_diamonds_earned'] as num).toInt();
        final adminEarned = (row['main_admin_diamonds_earned'] as num).toInt();
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            duration: const Duration(milliseconds: 900),
            content: Text('${gift['emoji'] ?? '🎁'} ${gift['name']} sent · x$comboCount · $spent coins · Host +$hostEarned diamonds${adminEarned > 0 ? ' · Admin +$adminEarned' : ''}'),
          ),
        );
      }
    } catch (error) {
      comboSendTimer?.cancel();
      comboSendTimer = null;
      if (mounted) {
        setState(() {
          activeComboGift = null;
          activeComboReceiver = null;
        });
        final message = error is PostgrestException &&
                error.message.toLowerCase().contains('not enough coins')
            ? 'Insufficient Coins. Gift bhejne ke liye wallet recharge karein.'
            : 'Gift send nahi ho saka. Dobara koshish karein.';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(message)),
        );
      }
    } finally {
      comboRequestInFlight = false;
    }
  }

  void _stopComboSend() {
    comboSendTimer?.cancel();
    comboSendTimer = null;
    if (!mounted) return;
    setState(() {
      activeComboGift = null;
      activeComboReceiver = null;
    });
  }

  Future<void> _handleRoomGiftEvent(PostgresChangePayload payload) async {
    final giftRow = Map<String, dynamic>.from(payload.newRecord);
    final giftId = giftRow['gift_id']?.toString();
    var emoji = '🎁';
    var giftName = 'Gift';
    var giftGroup = '';
    if (giftId != null) {
      try {
        final catalogGift = await Supabase.instance.client
            .from('gift_catalog')
            .select('emoji, name, gift_group')
            .eq('id', giftId)
            .maybeSingle();
        emoji = (catalogGift?['emoji'] ?? emoji).toString();
        giftName = (catalogGift?['name'] ?? giftName).toString();
        giftGroup = (catalogGift?['gift_group'] ?? '').toString();
      } catch (_) {}
    }
    if (!mounted) return;
    await _loadRoomDiamonds();
    await _loadRoomGiftCoins();
    roomGiftAnimationTimer?.cancel();
    setState(() {
      latestRoomGift = {...giftRow, 'emoji': emoji, 'gift_name': giftName, 'gift_group': giftGroup};
      showRoomGiftAnimation = true;
    });
    roomGiftAnimationTimer = Timer(
      Duration(milliseconds: giftGroup.toUpperCase() == 'CP' ? 5000 : 2400),
      () {
        if (!mounted) return;
        setState(() => showRoomGiftAnimation = false);
      },
    );
  }

  Future<void> _handleCpGiftRequestEvent(PostgresChangePayload payload) async {
    final request = Map<String, dynamic>.from(payload.newRecord);
    final myId = Supabase.instance.client.auth.currentUser?.id;
    final requestId = request['id']?.toString();
    if (!mounted || myId == null || requestId == null ||
        request['receiver_id']?.toString() != myId ||
        request['status']?.toString() != 'pending' ||
        !handledCpGiftRequests.add(requestId)) return;

    final expiresAt = DateTime.tryParse(request['expires_at']?.toString() ?? '');
    final remaining = expiresAt == null ? '24 hours' : _cpRemainingTime(expiresAt);
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        title: const Text('❤️ CP Gift Request'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text((request['gift_name'] ?? 'CP Gift').toString(),
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Text('You have $remaining to Accept or Reject this request.'),
            const SizedBox(height: 8),
            const Text('Diamonds have already been credited. Your response will not change the wallet balance.',
              style: TextStyle(fontSize: 12, color: Colors.black54)),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () async {
              try {
                await Supabase.instance.client.rpc('jimy_cp_respond_gift', params: {
                  'p_request_id': requestId, 'p_accept': false,
                });
                if (dialogContext.mounted) Navigator.pop(dialogContext);
                if (mounted) ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('CP gift rejected. Diamonds remain in your wallet.')),
                );
              } catch (error) {
                if (mounted) ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Response failed: $error')),
                );
              }
            },
            child: const Text('Reject'),
          ),
          FilledButton(
            onPressed: () async {
              try {
                await Supabase.instance.client.rpc('jimy_cp_respond_gift', params: {
                  'p_request_id': requestId, 'p_accept': true,
                });
                if (dialogContext.mounted) Navigator.pop(dialogContext);
                if (mounted) ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('CP gift accepted! ❤️')),
                );
              } catch (error) {
                if (mounted) ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Response failed: $error')),
                );
              }
            },
            child: const Text('Accept'),
          ),
        ],
      ),
    );
  }

  String _cpRemainingTime(DateTime expiresAt) {
    final duration = expiresAt.difference(DateTime.now());
    if (duration.isNegative) return '0 minutes';
    final hours = duration.inHours;
    final minutes = duration.inMinutes.remainder(60);
    return hours > 0 ? '$hours hours $minutes minutes' : '$minutes minutes';
  }

  void _handleSeatEmojiEvent(PostgresChangePayload payload) {
    final row = payload.newRecord;
    final userId = row['user_id']?.toString();
    final emoji = row['emoji']?.toString();
    if (userId == null || emoji == null || !occupants.values.contains(userId)) return;
    seatEmojiTimers[userId]?.cancel();
    setState(() => activeSeatEmojis[userId] = emoji);
    seatEmojiTimers[userId] = Timer(const Duration(seconds: 2), () {
      if (!mounted) return;
      setState(() => activeSeatEmojis.remove(userId));
      seatEmojiTimers.remove(userId);
    });
  }

  Future<void> _addChatEmoji() async {
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) return;
    if (!occupants.values.contains(user.id)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Pehle apni seat par baithain.')),
      );
      return;
    }
    const emojis = ['😀', '😂', '😍', '🥰', '😎', '😭', '🔥', '👏', '❤️', '👍', '🎉', '🥳', '😘', '💯', '🤩', '😮', '🙌', '💖', '🌹', '🦋'];
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Choose a seat emoji', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              const SizedBox(height: 12),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: emojis.map((emoji) => InkWell(
                  onTap: () async {
                    Navigator.pop(sheetContext);
                    try {
                      await Supabase.instance.client.from('room_emoji_reactions').insert({
                        'room_id': widget.roomId,
                        'user_id': user.id,
                        'emoji': emoji,
                      });
                    } catch (error) {
                      if (!mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Emoji send nahi hua: $error')),
                      );
                    }
                  },
                  child: Padding(
                    padding: const EdgeInsets.all(5),
                    child: Image.network(
                      seatEmojiGifUrls[emoji]!,
                      width: 48,
                      height: 48,
                      fit: BoxFit.contain,
                      errorBuilder: (_, __, ___) => Text(emoji, style: const TextStyle(fontSize: 32)),
                    ),
                  ),
                )).toList(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final currentUserId = Supabase.instance.client.auth.currentUser?.id;
    final occupiedCount = occupants.length;
    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF064B36),
        foregroundColor: const Color(0xFFFFE58A),
        elevation: 0,
        titleSpacing: 0,
        title: Row(
          children: [
            Container(
              width: 39, height: 39,
              decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: const Color(0xFFFFD86A), width: 2), color: const Color(0xFF0B6546)),
              child: const Icon(Icons.graphic_eq, color: Color(0xFFFFE58A), size: 22),
            ),
            const SizedBox(width: 9),
            Expanded(
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(widget.roomName, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Colors.white)),
                Text('🪙 $totalRoomGiftCoins total gifting coins', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, color: Color(0xFFFFE58A), fontWeight: FontWeight.w600)),
              ]),
            ),
          ],
        ),
        actions: [
          if (currentUserId == widget.hostId || isRoomAdmin) IconButton(onPressed: _showRoomManagement, icon: const Icon(Icons.tune), tooltip: 'Room Management'),
          TextButton.icon(
            onPressed: changingSeat ? null : _leaveRoom,
            icon: const Icon(Icons.exit_to_app),
            label: const Text('Exit Room'),
          ),
        ],
      ),
      body: Stack(
        children: [
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xFF160B2B), Color(0xFF32104F), Color(0xFF090D25)],
                ),
                image: roomThemeImageUrl == null ? null : DecorationImage(
                  image: NetworkImage(roomThemeImageUrl!),
                  fit: BoxFit.cover,
                  colorFilter: ColorFilter.mode(Colors.black.withOpacity(0.34), BlendMode.darken),
                  onError: (_, __) {},
                ),
              ),
            ),
          ),
          AnimatedPositioned(
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOutCubic,
            left: 0,
            right: 0,
            top: roomPeoplePanelOpen ? 0 : -190,
            child: Material(
              color: const Color(0xEE064B36),
              elevation: 10,
              borderRadius: const BorderRadius.vertical(bottom: Radius.circular(18)),
              child: SafeArea(
                bottom: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 42, 12, 12),
                  child: SizedBox(
                    height: 132,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(children: [
                          Expanded(
                            child: InkWell(
                              onTap: () => setState(() => roomAdminTabSelected = false),
                              child: Text('Viewers • ${onlineRoomUsers.length}',
                                style: TextStyle(color: roomAdminTabSelected ? Colors.white70 : const Color(0xFFFFE58A), fontWeight: FontWeight.bold)),
                            ),
                          ),
                          TextButton(
                            onPressed: () => setState(() => roomAdminTabSelected = true),
                            child: Text('Room Admin  ›',
                              style: TextStyle(color: roomAdminTabSelected ? const Color(0xFFFFE58A) : Colors.white70, fontWeight: FontWeight.bold)),
                          ),
                        ]),
                        const SizedBox(height: 5),
                        Expanded(
                          child: roomAdminTabSelected
                            ? Align(
                                alignment: Alignment.centerLeft,
                                child: (currentUserId == widget.hostId || isRoomAdmin)
                                  ? OutlinedButton.icon(
                                      onPressed: loadingRoomAdmins ? null : _showRoomAdminManager,
                                      icon: const Icon(Icons.admin_panel_settings, size: 17),
                                      label: Text(loadingRoomAdmins ? 'Loading...' : 'Manage Room Admins'),
                                      style: OutlinedButton.styleFrom(foregroundColor: Colors.white, side: const BorderSide(color: Color(0xFFFFD86A))),
                                    )
                                  : const Text('Host managed', style: TextStyle(color: Colors.white70, fontSize: 12)),
                              )
                            : SingleChildScrollView(
                                child: Wrap(
                                  spacing: 5,
                                  runSpacing: 5,
                                  children: onlineRoomUsers.map((id) => Chip(
                                    visualDensity: VisualDensity.compact,
                                    avatar: const Icon(Icons.person, size: 16),
                                    label: Text(id == currentUserId ? 'You' : 'User ${id.length > 6 ? id.substring(0, 6) : id}', style: const TextStyle(fontSize: 11)),
                                  )).toList(),
                                ),
                              ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            top: 3,
            left: 0,
            right: 0,
            child: Center(
              child: GestureDetector(
                onTap: () => setState(() => roomPeoplePanelOpen = !roomPeoplePanelOpen),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 3),
                  decoration: BoxDecoration(
                    color: const Color(0xEE064B36),
                    border: Border.all(color: const Color(0xFFFFD86A), width: 1),
                    borderRadius: const BorderRadius.vertical(bottom: Radius.circular(12)),
                  ),
                  child: Icon(roomPeoplePanelOpen ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down, color: const Color(0xFFFFE58A), size: 22),
                ),
              ),
            ),
          ),
          AnimatedPositioned(
            duration: const Duration(milliseconds: 320),
            curve: Curves.easeOutCubic,
            left: 0,
            right: 0,
            top: chatPanelOpen ? 0 : MediaQuery.of(context).size.height,
            height: MediaQuery.of(context).size.height,
            child: IgnorePointer(
              ignoring: !chatPanelOpen,
              child: Material(
                color: const Color(0xD90B3026),
                child: SafeArea(child: Column(children: [
                  GestureDetector(
                    onVerticalDragEnd: (_) => setState(() => chatPanelOpen = false),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 10, 12),
                      child: Row(children: [
                        const Expanded(child: Text('Room Chat', style: TextStyle(color: Color(0xFFFFE58A), fontSize: 20, fontWeight: FontWeight.bold))),
                        IconButton(onPressed: () => setState(() => chatPanelOpen = false), icon: const Icon(Icons.keyboard_arrow_down, color: Colors.white, size: 30)),
                      ]),
                    ),
                  ),
                  Expanded(child: messages.isEmpty
                    ? const Center(child: Text('No messages yet. Start the conversation!', style: TextStyle(color: Colors.white70)))
                    : ListView.builder(
                        reverse: true,
                        padding: const EdgeInsets.all(14),
                        itemCount: messages.length,
                        itemBuilder: (context, index) {
                          final item = messages[messages.length - 1 - index];
                          final sender = (item['sender_id'] ?? '').toString();
                          final mine = sender == currentUserId;
                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 7),
                            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              if (!mine) Container(
                                width: 42, height: 42,
                                decoration: BoxDecoration(shape: BoxShape.circle, gradient: const LinearGradient(colors: [Color(0xFFFFE58A), Color(0xFF9B6A19)]), border: Border.all(color: const Color(0xFFFFE58A), width: 2)),
                                child: const Icon(Icons.person, color: Color(0xFF075034), size: 25),
                              ),
                              if (!mine) const SizedBox(width: 8),
                              Expanded(child: Align(
                                alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
                                child: ConstrainedBox(
                                  constraints: const BoxConstraints(maxWidth: 310),
                                  child: Column(crossAxisAlignment: mine ? CrossAxisAlignment.end : CrossAxisAlignment.start, children: [
                                    Row(mainAxisSize: MainAxisSize.min, children: [
                                      Flexible(child: Text(item['is_welcome'] == true ? 'JIMY LIVE' : (mine ? 'You' : 'User ${sender.length > 6 ? sender.substring(0, 6) : sender}'), maxLines: 1, overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w600))),
                                      const SizedBox(width: 6),
                                      Container(padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2), decoration: BoxDecoration(gradient: const LinearGradient(colors: [Color(0xFFFFE76A), Color(0xFF00BFA5)]), borderRadius: BorderRadius.circular(12)), child: const Text('VIP', style: TextStyle(color: Color(0xFF06452F), fontSize: 10, fontWeight: FontWeight.bold))),
                                      const SizedBox(width: 5),
                                      const Icon(Icons.workspace_premium, color: Color(0xFFFFD86A), size: 19),
                                    ]),
                                    Container(
                                      margin: const EdgeInsets.only(top: 5),
                                      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
                                      decoration: BoxDecoration(
                                        gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF07512B), Color(0xFF063D20), Color(0xFF0B5B32)]),
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(color: const Color(0xFFFFD86A), width: 2),
                                        boxShadow: const [BoxShadow(color: Color(0x66D9A52B), blurRadius: 7)],
                                      ),
                                      child: Text((item['message'] ?? '').toString(), style: const TextStyle(color: Colors.white, fontSize: 17, height: 1.25)),
                                    ),
                                  ]),
                                ),
                              )),
                            ]),
                          );
                        },
                      )),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
                    child: Row(children: [
                      Expanded(child: TextField(
                        controller: chatController,
                        style: const TextStyle(color: Colors.white),
                        maxLength: 500,
                        decoration: InputDecoration(
                          hintText: 'Write a message...',
                          hintStyle: const TextStyle(color: Colors.white60),
                          counterText: '',
                          filled: true,
                          fillColor: Colors.white.withOpacity(0.12),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
                          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        ),
                        onSubmitted: (_) => _sendMessage(),
                      )),
                      IconButton(onPressed: _sendMessage, icon: const Icon(Icons.send_rounded, color: Color(0xFFFFE58A), size: 28)),
                    ]),
                  ),
                ])),
              ),
            ),
          ),
          ListView(padding: const EdgeInsets.fromLTRB(12, 10, 12, 16), children: [
        Container(
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 12),
          decoration: BoxDecoration(
            color: Colors.black.withOpacity(0.10),
            image: roomThemeImageUrl == null ? null : DecorationImage(
              image: NetworkImage(roomThemeImageUrl!),
              fit: BoxFit.cover,
              colorFilter: ColorFilter.mode(Colors.black.withOpacity(0.38), BlendMode.darken),
              onError: (_, __) {},
            ),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: neonRoomFrame ? const Color(0xFFFFD85C) : Colors.white24, width: neonRoomFrame ? 1.6 : 1),
            boxShadow: neonRoomFrame ? [const BoxShadow(color: Color(0x66FFD85C), blurRadius: 15)] : const [],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                const Expanded(child: Text('Seats', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.white))),
                if (loadingSeats || changingSeat)
                  const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                IconButton(onPressed: _loadSeats, icon: const Icon(Icons.refresh, color: Colors.white), tooltip: 'Refresh seats'),
              ]),
              const SizedBox(height: 8),
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 560),
                  child: GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: currentCapacity,
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 5,
                      mainAxisSpacing: 14,
                      crossAxisSpacing: 8,
                      childAspectRatio: 0.52,
                    ),
                    itemBuilder: (context, index) {
                      final seatNumber = index + 1;
                      final isHostSeat = seatNumber == 1;
                      final occupantId = occupants[seatNumber];
                      final isMine = occupantId != null && occupantId == currentUserId;
                      final isOccupied = occupantId != null;
                      final isLocked = lockedSeats.contains(seatNumber);
                      final canManageSeats = currentUserId == widget.hostId || isRoomAdmin;
                      final label = isMine
                          ? 'You'
                          : isOccupied
                              ? (isHostSeat ? 'Host' : 'Occupied')
                              : isHostSeat
                                  ? 'Seat 1'
                                  : 'Seat $seatNumber';
                      final canSelectSeat = (!isOccupied || isMine) && !isLocked;
                      final canSelectHostSeat = !isHostSeat || currentUserId == widget.hostId || isRoomAdmin;
                      return InkWell(
                        borderRadius: BorderRadius.circular(40),
                        onTap: !canSelectSeat || !canSelectHostSeat ? null : () => _takeSeat(seatNumber),
                        child: Column(mainAxisSize: MainAxisSize.min, children: [
                          Stack(
                            alignment: Alignment.center,
                            clipBehavior: Clip.none,
                            children: [
                              Container(
                                width: 58,
                                height: 58,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: isLocked ? const Color(0xFF35574B) : const Color(0xFF0B5B40).withOpacity(0.78),
                                  border: Border.all(color: const Color(0xFFFFD85C), width: 2.2),
                                  boxShadow: const [BoxShadow(color: Color(0x66FFD85C), blurRadius: 8, spreadRadius: 1)],
                                ),
                                child: Icon(
                                  isLocked ? Icons.lock : isOccupied ? Icons.person : Icons.chair_alt,
                                  size: 30,
                                  color: const Color(0xFFFFE58A),
                                ),
                              ),
                              if (occupantId != null && activeSeatEmojis.containsKey(occupantId))
                                Positioned(
                                  top: -29 * 0.25,
                                  child: TweenAnimationBuilder<double>(
                                    key: ValueKey('${occupantId}-${activeSeatEmojis[occupantId]}'),
                                    tween: Tween(begin: 0.35, end: 1),
                                    duration: const Duration(milliseconds: 350),
                                    curve: Curves.elasticOut,
                                    builder: (context, scale, child) => Transform.scale(scale: scale, child: child),
                                    child: Image.network(
                                      seatEmojiGifUrls[activeSeatEmojis[occupantId]!] ?? '',
                                      width: 29 * 1.75,
                                      height: 29 * 1.75,
                                      fit: BoxFit.contain,
                                      errorBuilder: (_, __, ___) => Text(activeSeatEmojis[occupantId]!, style: const TextStyle(fontSize: 30)),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 5),
                          Text(isOccupied ? label : 'No.$seatNumber', maxLines: 1, overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Colors.white)),
                          Container(
                            margin: const EdgeInsets.only(top: 3),
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
                            decoration: BoxDecoration(color: Colors.white.withOpacity(0.18), borderRadius: BorderRadius.circular(12)),
                            child: const Text('❤️ 0', style: TextStyle(fontSize: 10, color: Colors.white, fontWeight: FontWeight.w600)),
                          ),
                          if (isOccupied && (roomDiamondsReceived[occupantId] ?? 0) > 0)
                            Text('💎 ${roomDiamondsReceived[occupantId]}',
                              maxLines: 1, overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF8BE9FF))),
                          if (isOccupied && (currentUserId == widget.hostId || isRoomAdmin) && occupantId != widget.hostId)
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              constraints: const BoxConstraints.tightFor(width: 30, height: 28),
                              padding: EdgeInsets.zero,
                              tooltip: (micMutedUsers[occupantId] ?? false) ? 'Unmute user' : 'Mute user',
                              onPressed: () => _setUserMic(occupantId!, !(micMutedUsers[occupantId] ?? false)),
                              icon: Icon((micMutedUsers[occupantId] ?? false) ? Icons.mic_off : Icons.mic, size: 18,
                                color: (micMutedUsers[occupantId] ?? false) ? Colors.red : Colors.green),
                            ),
                          if (!isHostSeat && canManageSeats)
                            Wrap(
                              alignment: WrapAlignment.center,
                              spacing: 0,
                              children: [
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  constraints: const BoxConstraints.tightFor(width: 30, height: 26),
                                  padding: EdgeInsets.zero,
                                  tooltip: isLocked ? 'Unlock seat' : 'Lock seat',
                                  onPressed: isOccupied ? null : () => _setSeatLock(seatNumber, !isLocked),
                                  icon: Icon(isLocked ? Icons.lock_open : Icons.lock_outline, size: 17,
                                    color: isLocked ? Colors.orange : Colors.white),
                                ),
                                if (isOccupied && occupantId != widget.hostId)
                                  IconButton(
                                    visualDensity: VisualDensity.compact,
                                    constraints: const BoxConstraints.tightFor(width: 30, height: 26),
                                    padding: EdgeInsets.zero,
                                    tooltip: 'Free seat',
                                    onPressed: () => _freeRoomSeat(seatNumber),
                                    icon: const Icon(Icons.person_remove_alt_1, size: 17, color: Colors.red),
                                  ),
                              ],
                            ),
                        ]),
                      );
                    },
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 22),
        const SizedBox(height: 8),
        if (showChatMessages && messages.isNotEmpty) ...[
          const SizedBox(height: 12),
          ...messages.reversed.take(3).toList().reversed.map((item) {
            final sender = (item['sender_id'] ?? '').toString();
            final mine = sender == currentUserId;
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                mainAxisAlignment: mine ? MainAxisAlignment.end : MainAxisAlignment.start,
                children: [
                  if (!mine) const CircleAvatar(
                    radius: 16,
                    backgroundColor: Color(0xFFFFD86A),
                    child: Icon(Icons.person, color: Color(0xFF075034), size: 19),
                  ),
                  if (!mine) const SizedBox(width: 6),
                  Flexible(
                    child: Container(
                      constraints: const BoxConstraints(maxWidth: 300),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: const Color(0xCC06452F),
                        borderRadius: BorderRadius.circular(9),
                        border: Border.all(color: const Color(0xFFFFD86A), width: 1.4),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(item['is_welcome'] == true ? 'JIMY LIVE' : (mine ? 'You' : 'User ${sender.length > 6 ? sender.substring(0, 6) : sender}'),
                            style: const TextStyle(color: Color(0xFFFFE58A), fontSize: 11, fontWeight: FontWeight.bold)),
                          Text((item['message'] ?? '').toString(),
                            style: const TextStyle(color: Colors.white, fontSize: 14)),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
          ]),
          if (showRoomGiftAnimation && latestRoomGift != null)
            if (latestRoomGift!['gift_group']?.toString().toUpperCase() == 'CP')
              Positioned.fill(
                child: Container(
                  color: const Color(0xE6000000),
                  child: Center(
                    child: TweenAnimationBuilder<double>(
                      key: ValueKey('cp-${latestRoomGift!['id']}'),
                      tween: Tween(begin: 0.2, end: 1),
                      duration: const Duration(milliseconds: 900),
                      curve: Curves.elasticOut,
                      builder: (context, scale, child) => Transform.scale(scale: scale, child: child),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text('❤️  JIMY LIVE CP  ❤️', style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold)),
                          const SizedBox(height: 22),
                          Text((latestRoomGift!['emoji'] ?? '💗').toString(), style: const TextStyle(fontSize: 112)),
                          const SizedBox(height: 16),
                          Text((latestRoomGift!['gift_name'] ?? 'CP Gift').toString(), style: const TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.bold)),
                          const SizedBox(height: 8),
                          const Text('A special CP gift was sent!', style: TextStyle(color: Colors.white70, fontSize: 15)),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          if (showRoomGiftAnimation && latestRoomGift != null && latestRoomGift!['gift_group']?.toString().toUpperCase() != 'CP')
            Positioned(
              top: 18,
              left: 12,
              right: 12,
              child: Center(
                child: TweenAnimationBuilder<double>(
                  key: ValueKey(latestRoomGift!['id']),
                  tween: Tween(begin: 0.45, end: 1),
                  duration: const Duration(milliseconds: 420),
                  curve: Curves.elasticOut,
                  builder: (context, scale, child) => Transform.scale(
                    scale: scale,
                    child: child,
                  ),
                  child: Material(
                    color: Colors.transparent,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
                      decoration: BoxDecoration(
                        color: const Color(0xEE6C3483),
                        borderRadius: BorderRadius.circular(24),
                        boxShadow: const [
                          BoxShadow(color: Colors.black26, blurRadius: 14, offset: Offset(0, 5)),
                        ],
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text((latestRoomGift!['emoji'] ?? '🎁').toString(),
                            style: const TextStyle(fontSize: 58)),
                          Text((latestRoomGift!['gift_name'] ?? 'Gift').toString(),
                            style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
                          Text('Gift sent in this room',
                            style: const TextStyle(color: Colors.white70, fontSize: 12)),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
      floatingActionButton: activeComboGift == null
          ? null
          : FloatingActionButton.extended(
              heroTag: 'room-gift-combo',
              onPressed: _startComboSend,
              backgroundColor: const Color(0xFF8E44AD),
              foregroundColor: Colors.white,
              icon: Text((activeComboGift!['emoji'] ?? '🎁').toString(), style: const TextStyle(fontSize: 22)),
              label: Text('TAP TO SEND  x$comboCount'),
            ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Container(
          padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
          decoration: BoxDecoration(
            color: const Color(0xFF873E9B),
            border: Border(top: BorderSide(color: Colors.white.withValues(alpha: 0.18))),
          ),
          child: Row(children: [
            IconButton(
              onPressed: () => setState(() => chatPanelOpen = !chatPanelOpen),
              icon: Icon(chatPanelOpen ? Icons.keyboard_arrow_down : Icons.chat_bubble_outline, color: const Color(0xFFFFE58A), size: 27),
              tooltip: 'Chat',
            ),
            Expanded(
              child: Container(
                height: 48,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(28),
                ),
                child: TextField(
                  controller: chatController,
                  style: const TextStyle(color: Colors.white),
                  minLines: 1,
                  maxLines: 1,
                  maxLength: 500,
                  decoration: const InputDecoration(
                    hintText: 'Say Hi',
                    hintStyle: TextStyle(color: Colors.white70, fontSize: 17),
                    border: InputBorder.none,
                    counterText: '',
                    contentPadding: EdgeInsets.only(bottom: 10),
                  ),
                  onSubmitted: (_) => _sendMessage(),
                ),
              ),
            ),
            IconButton(
              onPressed: _addChatEmoji,
              icon: const Icon(Icons.sentiment_satisfied_alt, color: Colors.white, size: 30),
              tooltip: 'Emoji',
            ),
            IconButton(
              onPressed: forceMuted ? null : () => setState(() => muted = !muted),
              icon: Icon((muted || forceMuted) ? Icons.mic_off : Icons.mic, color: (muted || forceMuted) ? Colors.redAccent : Colors.white, size: 30),
              tooltip: forceMuted ? 'Muted by Host/Admin' : muted ? 'Unmute' : 'Mute',
            ),
            IconButton(
              onPressed: () => ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Games are coming soon!')),
              ),
              icon: const Icon(Icons.sports_esports, color: Colors.white, size: 30),
              tooltip: 'Games',
            ),
            IconButton(onPressed: _showRoomCpRequest, icon: const Icon(Icons.favorite, color: Color(0xFFFFB6D9), size: 29), tooltip: 'CP Request'),
            IconButton(onPressed: _showRoomGiftPanel, icon: const Icon(Icons.card_giftcard, color: Colors.white, size: 32), tooltip: 'Gifts'),
            if (currentUserId == widget.hostId || isRoomAdmin) IconButton(onPressed: _showRoomManagement, icon: const Icon(Icons.tune, color: Colors.white, size: 29), tooltip: 'Room Management'),
          ]),
        ),
      ),
    );
  }
}

class GiftsPage extends StatefulWidget {
  const GiftsPage({super.key, required this.coins, required this.onGift});
  final int coins;
  final ValueChanged<int> onGift;
  @override
  State<GiftsPage> createState() => _GiftsPageState();
}

class _GiftsPageState extends State<GiftsPage> {
  int combo = 1;
  @override
  Widget build(BuildContext context) => ListView(padding: const EdgeInsets.all(18), children: [
    const Text('Gift centre', style: TextStyle(fontSize: 21, fontWeight: FontWeight.bold)),
    const SizedBox(height: 6),
    Text('Available demo coins: ${widget.coins}'),
    const SizedBox(height: 18),
    const Text('Select gift combo', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
    const SizedBox(height: 10),
    Wrap(spacing: 8, children: [1, 5, 10, 20].map((n) => ChoiceChip(
      label: Text('${n}x'),
      selected: combo == n,
      onSelected: (_) => setState(() => combo = n),
    )).toList()),
    const SizedBox(height: 18),
    const Text('Send gifts', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
    const SizedBox(height: 8),
    _GiftTile(emoji: '🌹', title: 'Rose', price: 10 * combo, onSend: widget.onGift),
    _GiftTile(emoji: '❤️', title: 'Heart', price: 50 * combo, onSend: widget.onGift),
    _GiftTile(emoji: '💎', title: 'Diamond', price: 100 * combo, onSend: widget.onGift),
    const SizedBox(height: 10),
    Text('Each tap sends the selected combo of ${combo}x. Gift sending is currently a local demo; live gift animations and transactions need backend integration.',
      style: const TextStyle(color: Colors.black54)),
  ]);
}

class WalletPage extends StatelessWidget {
  const WalletPage({super.key, required this.coins, required this.diamonds, required this.loading, required this.onRefresh, required this.onGift});
  final int coins;
  final int diamonds;
  final bool loading;
  final Future<void> Function() onRefresh;
  final ValueChanged<int> onGift;
  @override
  Widget build(BuildContext context) => ListView(padding: const EdgeInsets.all(18), children: [
    Card(child: Padding(padding: const EdgeInsets.all(24), child: Column(children: [
      const Icon(Icons.account_balance_wallet, size: 48, color: Colors.amber),
      const SizedBox(height: 8),
      const Text('Live wallet balance'),
      Text(loading ? 'Loading...' : '$coins coins', style: const TextStyle(fontSize: 30, fontWeight: FontWeight.bold)),
      Text('$diamonds diamonds', style: const TextStyle(fontSize: 18)),
      const SizedBox(height: 8),
      OutlinedButton.icon(onPressed: loading ? null : onRefresh, icon: const Icon(Icons.refresh), label: const Text('Refresh balance')),
    ]))),
    const SizedBox(height: 12),
    const Text('Gift catalogue preview', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
    _GiftTile(emoji: '🌹', title: 'Rose', price: 10, onSend: onGift),
    _GiftTile(emoji: '❤️', title: 'Heart', price: 50, onSend: onGift),
    _GiftTile(emoji: '💎', title: 'Diamond', price: 100, onSend: onGift),
    const SizedBox(height: 12),
    const Text('Wallet balances are loaded from Supabase. Gift sending, coin purchases and withdrawals are not connected yet.', style: TextStyle(color: Colors.black54)),
  ]);
}

class _GiftTile extends StatelessWidget {
  const _GiftTile({required this.emoji, required this.title, required this.price, required this.onSend});
  final String emoji;
  final String title;
  final int price;
  final ValueChanged<int> onSend;
  @override
  Widget build(BuildContext context) => Card(child: ListTile(
    leading: Text(emoji, style: const TextStyle(fontSize: 26)),
    title: Text(title),
    trailing: FilledButton.tonal(onPressed: () => onSend(price), child: Text('Send · $price')),
  ));
}

class ProfilePage extends StatelessWidget {
  const ProfilePage({super.key, required this.name, required this.publicId, required this.gifts, required this.role, required this.roleLoading, required this.onEdit, required this.onLogout, required this.onCp, required this.onHost, required this.onAdmin, required this.onAgency, required this.onRoles});
  final String name;
  final int? publicId;
  final int gifts;
  final String? role;
  final bool roleLoading;
  final VoidCallback onEdit;
  final VoidCallback onLogout;
  final VoidCallback onCp;
  final VoidCallback onHost;
  final VoidCallback onAdmin;
  final VoidCallback onAgency;
  final VoidCallback onRoles;
  @override
  Widget build(BuildContext context) => ListView(padding: const EdgeInsets.all(18), children: [
    const SizedBox(height: 18),
    const Center(child: CircleAvatar(radius: 42, child: Icon(Icons.person, size: 42))),
    const SizedBox(height: 12),
    Center(child: Text(name, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.bold))),
    if (publicId != null) Center(child: SelectableText('JIMY ID: $publicId', style: const TextStyle(fontWeight: FontWeight.w700, color: Color(0xFF873E9B)))), 
    Center(child: Text('$gifts demo gift coins sent', style: const TextStyle(color: Colors.black54))),
    const SizedBox(height: 18),
    Card(child: ListTile(leading: const Icon(Icons.edit), title: const Text('Edit display name'), trailing: const Icon(Icons.chevron_right), onTap: onEdit)),
    Card(child: ListTile(leading: const Icon(Icons.favorite, color: Color(0xFFE879B9)), title: const Text('My CP'), subtitle: const Text('Partner, requests and CP levels'), trailing: const Icon(Icons.chevron_right), onTap: onCp)),
    if (roleLoading) const Card(child: ListTile(title: Text('Loading account role...'))),
    if (!roleLoading && role == 'host') Card(child: ListTile(leading: const Icon(Icons.mic), title: const Text('Host dashboard'), subtitle: const Text('Manage your host room'), trailing: const Icon(Icons.chevron_right), onTap: onHost)),
    if (!roleLoading && ['main_admin', 'manager', 'coin_merchant', 'super_admin', 'admin'].contains(role))
      Card(child: ListTile(leading: const Icon(Icons.manage_accounts), title: const Text('Role management'), subtitle: const Text('Appoint team members'), trailing: const Icon(Icons.chevron_right), onTap: onRoles)),
    if (!roleLoading && role == 'agency_owner') const MyAgencyProfileCard(),
    if (!roleLoading && ['main_admin', 'super_admin', 'admin', 'agency_owner'].contains(role))
      Card(child: ListTile(leading: const Icon(Icons.groups), title: const Text('Agency management'), subtitle: const Text('Manage your agency'), trailing: const Icon(Icons.chevron_right), onTap: onAgency)),
    if (!roleLoading && ['main_admin', 'manager', 'coin_merchant', 'super_admin', 'admin'].contains(role))
      Card(child: ListTile(leading: const Icon(Icons.admin_panel_settings), title: const Text('Admin dashboard'), subtitle: const Text('Platform administration'), trailing: const Icon(Icons.chevron_right), onTap: onAdmin)),
    Card(child: ListTile(leading: const Icon(Icons.logout), title: const Text('Log out'), subtitle: const Text('Sign out to register or use another account'), onTap: onLogout)),
    const Padding(padding: EdgeInsets.only(top: 12), child: Text('Profile is stored only during this app session. Sign-in and cloud profiles are not connected.', style: TextStyle(color: Colors.black54))),
  ]);
}


class RoleManagementPage extends StatefulWidget {
  const RoleManagementPage({super.key, required this.actorRole});
  final String actorRole;
  @override
  State<RoleManagementPage> createState() => _RoleManagementPageState();
}

class _RoleManagementPageState extends State<RoleManagementPage> {
  final userIdController = TextEditingController();
  String? selectedRole;
  bool saving = false;
  bool loadingMembers = false;
  List<Map<String, dynamic>> roleMembers = [];

  List<String> get allowedRoles {
    switch (widget.actorRole) {
      case 'main_admin': return ['manager', 'coin_merchant', 'agency_owner'];
      case 'manager': return ['super_admin', 'admin', 'coin_seller'];
      case 'super_admin': return ['admin', 'agency_owner'];
      case 'admin': return ['agency_owner'];
      case 'coin_merchant': return ['coin_seller'];
      default: return [];
    }
  }

  @override
  void initState() {
    super.initState();
    if (['main_admin', 'manager', 'super_admin'].contains(widget.actorRole)) _loadRoleMembers();
  }

  @override
  void dispose() {
    userIdController.dispose();
    super.dispose();
  }

  Future<void> _loadRoleMembers() async {
    setState(() => loadingMembers = true);
    try {
      final rows = await Supabase.instance.client.rpc('jimy_role_removal_members');
      if (!mounted) return;
      setState(() {
        roleMembers = List<Map<String, dynamic>>.from(rows);
        loadingMembers = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => loadingMembers = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Team list load nahi hui: $error')));
    }
  }

  Future<void> _removeRole(Map<String, dynamic> member) async {
    final id = (member['public_id'] as num).toInt();
    final role = (member['role'] ?? '').toString();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Remove role?'),
        content: Text('JIMY ID $id ka $role role remove ho jayega aur account normal Host ban jayega. Account, coins aur diamonds safe rahenge.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Remove role')),
        ],
      ),
    );
    if (confirmed != true) return;
    setState(() => saving = true);
    try {
      await Supabase.instance.client.rpc('jimy_remove_role_by_public_id', params: {'p_public_id': id});
      await _loadRoleMembers();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('JIMY ID $id ab normal Host hai.')));
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Role remove nahi hua: $error')));
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<void> _appoint() async {
    final id = userIdController.text.trim();
    if (id.isEmpty || selectedRole == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enter the 6-digit JIMY ID and select a role.')));
      return;
    }
    setState(() => saving = true);
    try {
      final publicId = int.tryParse(id);
      if (publicId == null || id.length != 6) {
        throw Exception('JIMY ID must be exactly 6 digits.');
      }
      await Supabase.instance.client.rpc('jimy_assign_role_by_public_id', params: {
        'p_public_id': publicId,
        'p_role': selectedRole,
      });
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Role assigned: $selectedRole')));
      userIdController.clear();
      setState(() => selectedRole = null);
      if (['main_admin', 'manager', 'super_admin'].contains(widget.actorRole)) await _loadRoleMembers();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Role assignment failed: $error')));
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Role management')),
    body: ListView(padding: const EdgeInsets.all(18), children: [
      const Text('Appoint team member', style: TextStyle(fontSize: 21, fontWeight: FontWeight.bold)),
      const SizedBox(height: 8),
      const Text('Only registered JIMY LIVE accounts can be appointed here. Enter the user’s 6-digit JIMY ID.'),
      const SizedBox(height: 16),
      TextField(
        controller: userIdController,
        keyboardType: TextInputType.number,
        maxLength: 6,
        decoration: const InputDecoration(labelText: '6-digit JIMY ID', hintText: '200000', border: OutlineInputBorder()),
      ),
      const SizedBox(height: 12),
      DropdownButtonFormField<String>(
        value: selectedRole,
        decoration: const InputDecoration(labelText: 'Assign role', border: OutlineInputBorder()),
        items: allowedRoles.map((r) => DropdownMenuItem(value: r, child: Text(r.replaceAll('_', ' ').toUpperCase()))).toList(),
        onChanged: saving ? null : (value) => setState(() => selectedRole = value),
      ),
      const SizedBox(height: 14),
      FilledButton.icon(
        onPressed: saving || allowedRoles.isEmpty ? null : _appoint,
        icon: saving ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.person_add),
        label: Text(saving ? 'Saving...' : 'Appoint role'),
      ),
      if (['main_admin', 'manager', 'super_admin'].contains(widget.actorRole)) ...[
        const SizedBox(height: 24),
        Text(widget.actorRole == 'main_admin' ? 'Remove Manager / Super Admin / Admin' : widget.actorRole == 'manager' ? 'Remove appointed Super Admin / Admin / Coin Seller' : 'Remove appointed Admin / Agency Owner', style: const TextStyle(fontSize: 19, fontWeight: FontWeight.bold)),
        const Text('Sirf aap ke appointed members list mein aayenge. Remove karne par user normal Host ban jayega; account aur wallet safe rahenge.'),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: loadingMembers ? null : _loadRoleMembers,
          icon: const Icon(Icons.refresh),
          label: const Text('Refresh team list'),
        ),
        if (loadingMembers) const Center(child: Padding(padding: EdgeInsets.all(16), child: CircularProgressIndicator())),
        if (!loadingMembers && roleMembers.isEmpty)
          const Card(child: Padding(padding: EdgeInsets.all(14), child: Text('Koi removable team member nahi mila.'))),
        ...roleMembers.map((member) {
          final id = (member['public_id'] as num).toInt();
          final role = (member['role'] ?? '').toString();
          return Card(child: ListTile(
            leading: const CircleAvatar(child: Icon(Icons.manage_accounts)),
            title: Text('JIMY ID: $id'),
            subtitle: Text(role.replaceAll('_', ' ').toUpperCase()),
            trailing: TextButton(
              onPressed: saving ? null : () => _removeRole(member),
              child: const Text('Remove'),
            ),
          ));
        }),
      ],
      const SizedBox(height: 14),
      const Text('Appointment and removal permissions are checked securely by Supabase.', style: TextStyle(color: Colors.black54)),
    ]),
  );
}

class AgencyPage extends StatefulWidget {
  const AgencyPage({super.key, required this.actorRole});
  final String actorRole;
  @override
  State<AgencyPage> createState() => _AgencyPageState();
}

class _AgencyPageState extends State<AgencyPage> {
  final agencyController = TextEditingController();
  final ownerController = TextEditingController();
  final hostController = TextEditingController();
  List<Map<String, dynamic>> agencies = [];
  List<Map<String, dynamic>> hosts = [];
  bool loading = true;
  bool saving = false;
  String? error;

  bool get canCreate => widget.actorRole == 'main_admin' || widget.actorRole == 'super_admin' || widget.actorRole == 'admin';
  bool get isOwner => widget.actorRole == 'agency_owner';

  @override
  void initState() {
    super.initState();
    _loadAgency();
  }

  @override
  void dispose() {
    agencyController.dispose();
    ownerController.dispose();
    hostController.dispose();
    super.dispose();
  }

  Future<void> _loadAgency() async {
    setState(() { loading = true; error = null; });
    try {
      final rows = await Supabase.instance.client.rpc(
        widget.actorRole == 'super_admin'
            ? 'jimy_super_admin_all_agencies'
            : canCreate
                ? 'jimy_my_created_agencies'
                : 'jimy_my_agency',
      );
      final loaded = List<Map<String, dynamic>>.from(rows);
      List<Map<String, dynamic>> hostRows = [];
      if (isOwner && loaded.isNotEmpty) {
        final result = await Supabase.instance.client.rpc('jimy_my_agency_hosts');
        hostRows = List<Map<String, dynamic>>.from(result);
      }
      if (!mounted) return;
      setState(() { agencies = loaded; hosts = hostRows; loading = false; });
    } catch (e) {
      if (!mounted) return;
      setState(() { error = e.toString(); loading = false; });
    }
  }

  Future<void> _createAgency() async {
    final name = agencyController.text.trim();
    final ownerText = ownerController.text.trim();
    final ownerId = int.tryParse(ownerText);
    if (name.length < 2 || ownerId == null || ownerText.length != 6) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Agency name aur 6-digit Agency Owner JIMY ID enter karein.')));
      return;
    }
    setState(() => saving = true);
    try {
      await Supabase.instance.client.rpc('jimy_create_agency', params: {
        'p_name': name,
        'p_owner_public_id': ownerId,
      });
      agencyController.clear();
      ownerController.clear();
      await _loadAgency();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Agency successfully created!')));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Agency create nahi hui: $e')));
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<void> _removeAgency(Map<String, dynamic> agency) async {
    final agencyId = (agency['agency_id'] ?? '').toString();
    final agencyName = (agency['agency_name'] ?? 'Agency').toString();
    if (agencyId.isEmpty || widget.actorRole != 'super_admin') return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Remove agency?'),
        content: Text('Kya aap "$agencyName" agency remove karna chahte hain? Agency ke Hosts ki membership hat jayegi aur Agency Owner normal Host ban jayega.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Remove')),
        ],
      ),
    );
    if (confirmed != true) return;
    setState(() => saving = true);
    try {
      await Supabase.instance.client.rpc(
        'jimy_super_admin_remove_agency',
        params: {'p_agency_id': agencyId},
      );
      await _loadAgency();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Agency successfully removed.')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Agency remove nahi hui: $e')),
      );
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<void> _addHost() async {
    final idText = hostController.text.trim();
    final id = int.tryParse(idText);
    if (id == null || idText.length != 6) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Host ka 6-digit JIMY ID enter karein.')));
      return;
    }
    setState(() => saving = true);
    try {
      await Supabase.instance.client.rpc('jimy_agency_add_host', params: {'p_host_public_id': id});
      hostController.clear();
      await _loadAgency();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Host agency mein add ho gaya.')));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Host add nahi hua: $e')));
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Agency management')),
    body: RefreshIndicator(
      onRefresh: _loadAgency,
      child: ListView(padding: const EdgeInsets.all(18), children: [
        if (loading) const Center(child: Padding(padding: EdgeInsets.all(20), child: CircularProgressIndicator())),
        if (error != null) Card(child: Padding(padding: const EdgeInsets.all(12), child: Text('Agency data load nahi hua: $error'))),
        if (canCreate) ...[
          Text(widget.actorRole == 'main_admin' ? 'Main Admin – Create agency' : widget.actorRole == 'super_admin' ? 'Super Admin – Create your agency' : 'Admin – Create your agency', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
          const Text('Apni agency ka naam aur pehle se appointed Agency Owner ka JIMY ID dein.'),
          const SizedBox(height: 12),
          TextField(controller: agencyController, maxLength: 60, decoration: const InputDecoration(labelText: 'Agency name', border: OutlineInputBorder())),
          const SizedBox(height: 8),
          TextField(controller: ownerController, keyboardType: TextInputType.number, maxLength: 6, decoration: const InputDecoration(labelText: 'Agency Owner – 6-digit JIMY ID', hintText: '200001', border: OutlineInputBorder())),
          const SizedBox(height: 8),
          FilledButton.icon(onPressed: saving ? null : _createAgency, icon: const Icon(Icons.add_business), label: Text(saving ? 'Creating...' : 'Create agency and assign owner')),
          const SizedBox(height: 16),
          Text(widget.actorRole == 'super_admin' ? 'All agencies – Remove any agency' : 'Your created agencies', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          if (!loading && agencies.isEmpty) const Text('Abhi koi agency nahi hai.'),
          ...agencies.map((a) => Card(child: ListTile(
            leading: const CircleAvatar(child: Icon(Icons.business)),
            title: Text('${a['agency_name'] ?? 'Agency'}'),
            subtitle: Text('Agency UID: ${a['agency_uid'] ?? '-'}  •  Owner JIMY ID: ${a['agency_owner_id'] ?? '-'}'),
            trailing: widget.actorRole == 'super_admin'
                ? IconButton(
                    tooltip: 'Remove agency',
                    onPressed: saving ? null : () => _removeAgency(a),
                    icon: const Icon(Icons.delete_outline, color: Colors.red),
                  )
                : null,
          ))),
        ],
        if (isOwner) ...[
          const Text('My Agency', style: TextStyle(fontSize: 21, fontWeight: FontWeight.bold)),
          if (!loading && agencies.isEmpty) const Card(child: ListTile(title: Text('Abhi aapko koi agency assign nahi hui.'))),
          ...agencies.map((a) => Card(child: ListTile(
            leading: const CircleAvatar(child: Icon(Icons.business)),
            title: Text('${a['agency_name'] ?? 'My Agency'}'),
            subtitle: Text('Agency UID: ${a['agency_uid'] ?? '-'}'),
          ))),
          if (agencies.isNotEmpty) ...[
            const SizedBox(height: 12),
            const Text('Add Host', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            TextField(controller: hostController, keyboardType: TextInputType.number, maxLength: 6, decoration: const InputDecoration(labelText: 'Host 6-digit JIMY ID', border: OutlineInputBorder())),
            const SizedBox(height: 8),
            FilledButton.icon(onPressed: saving ? null : _addHost, icon: const Icon(Icons.person_add), label: Text(saving ? 'Adding...' : 'Add Host')),
            const SizedBox(height: 12),
            const Text('My Agency Hosts', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            if (hosts.isEmpty) const Text('Abhi koi Host add nahi hua.'),
            ...hosts.map((h) => Card(child: ListTile(
              leading: const CircleAvatar(child: Icon(Icons.mic)),
              title: Text('JIMY ID: ${h['public_id']}'),
              subtitle: const Text('Host'),
            ))),
          ],
        ],
      ]),
    ),
  );
}

class MyAgencyProfileCard extends StatefulWidget {
  const MyAgencyProfileCard({super.key});
  @override
  State<MyAgencyProfileCard> createState() => _MyAgencyProfileCardState();
}

class _MyAgencyProfileCardState extends State<MyAgencyProfileCard> {
  bool loading = true;
  bool uploading = false;
  Map<String, dynamic>? agency;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final rows = await Supabase.instance.client.rpc('jimy_my_agency');
      if (!mounted) return;
      setState(() {
        final list = List<Map<String, dynamic>>.from(rows);
        agency = list.isEmpty ? null : list.first;
        loading = false;
      });
    } catch (e) {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> _uploadLogo() async {
    if (agency == null || uploading) return;
    try {
      final picked = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 85);
      if (picked == null) return;
      setState(() => uploading = true);
      final bytes = await picked.readAsBytes();
      final agencyId = agency!['agency_id'].toString();
      final ext = picked.name.contains('.') ? picked.name.split('.').last.toLowerCase() : 'jpg';
      // Use a unique object path for every logo change to avoid CDN caching
      // and avoid requiring UPDATE permission on an existing Storage object.
      final path = '$agencyId/logo_${DateTime.now().millisecondsSinceEpoch}.$ext';
      final storage = Supabase.instance.client.storage.from('agency-logos');
      await storage.uploadBinary(path, bytes, fileOptions: FileOptions(upsert: false, contentType: picked.mimeType ?? 'image/jpeg'));
      final url = storage.getPublicUrl(path);
      await Supabase.instance.client.rpc('jimy_update_agency_logo', params: {'p_logo_url': url});
      await _load();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Agency logo updated!')));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Logo upload failed: $e')));
    } finally {
      if (mounted) setState(() => uploading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (loading) return const Card(child: ListTile(leading: Icon(Icons.business), title: Text('Loading agency...')));
    if (agency == null) return const Card(child: ListTile(leading: Icon(Icons.business), title: Text('No agency assigned yet')));
    final logo = (agency!['logo_url'] ?? '').toString();
    final count = (agency!['host_count'] as num?)?.toInt() ?? 0;
    return Card(child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          CircleAvatar(radius: 30, backgroundImage: logo.isNotEmpty ? NetworkImage(logo) : null,
            child: logo.isEmpty ? const Icon(Icons.business, size: 30) : null),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${agency!['agency_name'] ?? 'My Agency'}', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
            Text('Agency UID: ${agency!['agency_uid'] ?? '-'}'),
            const Text('Agency Owner', style: TextStyle(color: Colors.green, fontWeight: FontWeight.w600)),
          ])),
          const Icon(Icons.verified, color: Colors.green),
        ]),
        const SizedBox(height: 10),
        Text('Total Hosts: $count'),
        const SizedBox(height: 8),
        OutlinedButton.icon(onPressed: uploading ? null : _uploadLogo,
          icon: uploading ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.add_a_photo),
          label: Text(uploading ? 'Uploading...' : logo.isEmpty ? 'Upload Agency Logo' : 'Change Agency Logo')),
      ]),
    ));
  }
}

class AdminPage extends StatefulWidget {
  const AdminPage({super.key, required this.actorRole});
  final String actorRole;
  @override
  State<AdminPage> createState() => _AdminPageState();
}

class _AdminPageState extends State<AdminPage> {
  List<Map<String, dynamic>> wallets = [];
  bool loading = false;
  String? loadError;

  bool get canViewWallets => widget.actorRole == 'main_admin' || widget.actorRole == 'manager';

  @override
  void initState() {
    super.initState();
    if (canViewWallets) _loadWallets();
  }

  Future<void> _loadWallets() async {
    setState(() { loading = true; loadError = null; });
    try {
      final rows = await Supabase.instance.client.rpc('jimy_visible_wallets');
      if (!mounted) return;
      setState(() {
        wallets = List<Map<String, dynamic>>.from(rows);
        loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() { loadError = error.toString(); loading = false; });
    }
  }

  int _total(String field) => wallets.fold<int>(
    0, (sum, row) => sum + ((row[field] as num?)?.toInt() ?? 0),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.actorRole == 'main_admin' ? 'Main Admin dashboard' : widget.actorRole == 'manager' ? 'Manager dashboard' : 'Admin dashboard')),
    body: ListView(padding: const EdgeInsets.all(18), children: [
      if (canViewWallets) ...[
        const Text('Users wallet balances', style: TextStyle(fontSize: 21, fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(child: Card(child: Padding(padding: const EdgeInsets.all(12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Total coins'), Text('${_total('coins')}', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
          ])))),
          Expanded(child: Card(child: Padding(padding: const EdgeInsets.all(12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Total diamonds'), Text('${_total('diamonds')}', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
          ])))),
        ]),
        const SizedBox(height: 8),
        FilledButton.tonal(
          onPressed: loading ? null : _loadWallets,
          child: const Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.refresh),
            SizedBox(width: 8),
            Text('Refresh balances'),
          ]),
        ),
        if (loading) const Center(child: Padding(padding: EdgeInsets.all(20), child: CircularProgressIndicator())),
        if (loadError != null) Card(child: Padding(padding: const EdgeInsets.all(12), child: Text('Wallets could not load: $loadError'))),
        if (!loading && loadError == null && wallets.isEmpty) const Card(child: Padding(padding: EdgeInsets.all(14), child: Text('No wallet records found.'))),
        ...wallets.map((wallet) => Card(child: ListTile(
          leading: const CircleAvatar(child: Icon(Icons.account_balance_wallet)),
          title: SelectableText('JIMY ID: ${wallet['public_id'] ?? 'Unknown'}'),
          subtitle: Text('Coins: ${wallet['coins'] ?? 0}   ·   Diamonds: ${wallet['diamonds'] ?? 0}'),
        ))),
      ] else ...[
        const Card(child: Padding(padding: EdgeInsets.all(16), child: Text('This dashboard does not have permission to view every user wallet. Main Admin and Manager can view users’ coin and diamond balances.'))),
        if (widget.actorRole == 'coin_merchant')
          const Card(child: ListTile(leading: Icon(Icons.store), title: Text('Coin Merchant'), subtitle: Text('You can appoint Coin Sellers from Role Management.'))),
        if (widget.actorRole == 'super_admin' || widget.actorRole == 'admin')
          const Card(child: ListTile(leading: Icon(Icons.business), title: Text('Agency operations'), subtitle: Text('Create agencies and assign Agency Owners in Agency Management.'))),
      ],
    ]),
  );
}

class HostPage extends StatelessWidget {
  const HostPage({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Host dashboard')),
    body: const Center(
      child: Padding(
        padding: EdgeInsets.all(24),
        child: Text('Welcome, Host! Your room management tools will appear here.'),
      ),
    ),
  );
}


class CpPage extends StatefulWidget {
  const CpPage({super.key});
  @override
  State<CpPage> createState() => _CpPageState();
}

class _CpPageState extends State<CpPage> {
  List<Map<String, dynamic>> relationships = [];
  bool loading = true;
  bool sending = false;

  @override
  void initState() {
    super.initState();
    _loadRelationships();
  }

  @override
  void dispose() {
    super.dispose();
  }

  Future<void> _loadRelationships() async {
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) { if (mounted) setState(() => loading = false); return; }
    try {
      final rows = await Supabase.instance.client.from('cp_relationships')
          .select('id, user_one, user_two, requested_by, status, cp_xp, cp_level, total_cp_coins, updated_at')
          .or('user_one.eq.${user.id},user_two.eq.${user.id}')
          .order('updated_at', ascending: false);
      if (!mounted) return;
      setState(() { relationships = List<Map<String, dynamic>>.from(rows); loading = false; });
    } catch (error) {
      if (!mounted) return;
      setState(() => loading = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('CP data could not load: $error')));
    }
  }

  Future<void> _respond(Map<String, dynamic> relation, bool accept) async {
    try {
      await Supabase.instance.client.rpc('jimy_cp_respond_request', params: {
        'p_relationship_id': relation['id'], 'p_accept': accept,
      });
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(accept ? 'CP activated! ❤️' : 'CP request rejected.')));
      await _loadRelationships();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not update CP request: $error')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final userId = Supabase.instance.client.auth.currentUser?.id;
    final active = relationships.where((r) => r['status'] == 'active').toList();
    final pending = relationships.where((r) => r['status'] == 'pending').toList();
    return RefreshIndicator(
      onRefresh: _loadRelationships,
      child: ListView(padding: const EdgeInsets.all(18), children: [
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            gradient: const LinearGradient(colors: [Color(0xFF8E44AD), Color(0xFFE879B9)]),
            borderRadius: BorderRadius.circular(20),
          ),
          child: const Column(children: [
            Icon(Icons.favorite, color: Colors.white, size: 42),
            SizedBox(height: 8),
            Text('JIMY LIVE CP', style: TextStyle(color: Colors.white, fontSize: 23, fontWeight: FontWeight.bold)),
            Text('Choose your CP partner from an occupied room seat.', textAlign: TextAlign.center, style: TextStyle(color: Colors.white)),
          ]),
        ),
        const SizedBox(height: 18),
        const SizedBox(height: 22),
        const Text('My CP Partner', style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold)),
        if (loading) const Center(child: Padding(padding: EdgeInsets.all(18), child: CircularProgressIndicator())),
        if (!loading && active.isEmpty) const Card(child: Padding(
          padding: EdgeInsets.all(16), child: Text('No active CP yet. Join a room and send a CP request from an occupied seat.'),
        )),
        ...active.map((relation) {
          final partner = relation['user_one'] == userId ? relation['user_two'] : relation['user_one'];
          final level = (relation['cp_level'] as num?)?.toInt() ?? 0;
          final xp = (relation['cp_xp'] as num?)?.toInt() ?? 0;
          final total = (relation['total_cp_coins'] as num?)?.toInt() ?? 0;
          final progress = level >= 10 ? 1.0 : total < 1000000 ? total / 1000000 : ((total - 1000000) % 500000) / 500000;
          return Card(child: Padding(padding: const EdgeInsets.all(16), child: Column(children: [
            const Icon(Icons.favorite, color: Color(0xFFE7549A), size: 42),
            const Text('❤️  CP ACTIVE  ❤️', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
            const SizedBox(height: 6),
            SelectableText('Partner ID: $partner', textAlign: TextAlign.center),
            const SizedBox(height: 8),
            Text('CP Level $level / 10', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            Text('$xp XP  ·  $total CP coins'),
            const SizedBox(height: 8),
            LinearProgressIndicator(value: progress),
            const SizedBox(height: 6),
            const Text('100,000 coins = 1 XP · Level 1 starts at 1,000,000 coins', textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: Colors.black54)),
          ])));
        }),
        if (pending.isNotEmpty) ...[
          const SizedBox(height: 16),
          const Text('Pending CP Requests', style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold)),
          ...pending.map((relation) {
            final incoming = relation['requested_by'] != userId;
            final partner = relation['user_one'] == userId ? relation['user_two'] : relation['user_one'];
            return Card(child: ListTile(
              leading: const Icon(Icons.favorite_border, color: Color(0xFFE879B9)),
              title: Text(incoming ? 'Incoming CP request' : 'Request sent'),
              subtitle: SelectableText('User ID: $partner'),
              trailing: incoming ? Wrap(spacing: 4, children: [
                IconButton(tooltip: 'Accept', onPressed: () => _respond(relation, true), icon: const Icon(Icons.check_circle, color: Colors.green)),
                IconButton(tooltip: 'Reject', onPressed: () => _respond(relation, false), icon: const Icon(Icons.cancel, color: Colors.red)),
              ]) : const Text('Waiting'),
            ));
          }),
        ],
        const SizedBox(height: 18),
        OutlinedButton.icon(onPressed: loading ? null : _loadRelationships, icon: const Icon(Icons.refresh), label: const Text('Refresh CP')),
      ]),
    );
  }
}