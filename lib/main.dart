import 'package:flutter/material.dart';

void main() => runApp(const JimyLiveApp());

class JimyLiveApp extends StatelessWidget {
  const JimyLiveApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'JIMY LIVE',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF8E44AD)),
        useMaterial3: true,
        scaffoldBackgroundColor: const Color(0xFFF8F6FA),
      ),
      home: const MainScreen(),
    );
  }
}

class MainScreen extends StatefulWidget {
  const MainScreen({super.key});

  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> {
  int tab = 0;
  int coins = 500;

  @override
  Widget build(BuildContext context) {
    final pages = [
      HomePage(coins: coins, onOpenRooms: () => setState(() => tab = 1)),
      const RoomsPage(),
      WalletPage(coins: coins),
      const ProfilePage(),
    ];
    return Scaffold(
      appBar: AppBar(
        title: const Text('JIMY LIVE', style: TextStyle(fontWeight: FontWeight.w800)),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 14),
            child: Chip(
              avatar: const Icon(Icons.monetization_on, color: Colors.amber),
              label: Text('$coins'),
            ),
          ),
        ],
      ),
      body: pages[tab],
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (value) => setState(() => tab = value),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'Home'),
          NavigationDestination(icon: Icon(Icons.mic_none), selectedIcon: Icon(Icons.mic), label: 'Rooms'),
          NavigationDestination(icon: Icon(Icons.account_balance_wallet_outlined), selectedIcon: Icon(Icons.account_balance_wallet), label: 'Wallet'),
          NavigationDestination(icon: Icon(Icons.person_outline), selectedIcon: Icon(Icons.person), label: 'Profile'),
        ],
      ),
    );
  }
}

class HomePage extends StatelessWidget {
  const HomePage({super.key, required this.coins, required this.onOpenRooms});
  final int coins;
  final VoidCallback onOpenRooms;

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(18),
    children: [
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
      const SizedBox(height: 20),
      const Text('Explore voice rooms', style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold)),
      const SizedBox(height: 10),
      Card(
        child: ListTile(
          leading: const CircleAvatar(child: Icon(Icons.mic)),
          title: const Text('Join a voice room'),
          subtitle: const Text('Choose a room and meet people'),
          trailing: const Icon(Icons.arrow_forward_ios, size: 16),
          onTap: onOpenRooms,
        ),
      ),
      const SizedBox(height: 12),
      Card(
        child: ListTile(
          leading: const Icon(Icons.card_giftcard, color: Colors.purple),
          title: const Text('Your demo wallet'),
          subtitle: Text('$coins demo coins'),
        ),
      ),
      const Padding(
        padding: EdgeInsets.only(top: 18),
        child: Text('Demo preview: voice calling, gifts, payments and withdrawals are not connected yet.',
          style: TextStyle(color: Colors.black54)),
      ),
    ],
  );
}

class RoomsPage extends StatelessWidget {
  const RoomsPage({super.key});
  static const List<int> capacities = [10, 12, 17, 20];

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(18),
    children: [
      const Text('Live voice rooms', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
      const SizedBox(height: 6),
      const Text('Select a room capacity. The host is included in the total seats.'),
      const SizedBox(height: 14),
      ...capacities.map((capacity) => Card(
        child: ListTile(
          leading: const CircleAvatar(child: Icon(Icons.graphic_eq)),
          title: Text('$capacity seats'),
          subtitle: Text('Host + up to ${capacity - 1} speakers'),
          trailing: FilledButton(
            onPressed: () => showDialog<void>(
              context: context,
              builder: (context) => AlertDialog(
                title: const Text('Demo room'),
                content: Text('This room supports $capacity total seats, including the host. Live audio is not connected yet.'),
                actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close'))],
              ),
            ),
            child: const Text('Join'),
          ),
        ),
      )),
    ],
  );
}

class WalletPage extends StatelessWidget {
  const WalletPage({super.key, required this.coins});
  final int coins;
  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(18),
    children: [
      Card(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(children: [
            const Icon(Icons.monetization_on, size: 48, color: Colors.amber),
            const SizedBox(height: 8),
            const Text('Demo coin balance'),
            Text('$coins', style: const TextStyle(fontSize: 32, fontWeight: FontWeight.bold)),
          ]),
        ),
      ),
      const SizedBox(height: 12),
      const Text('Gift catalogue (demo)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
      const ListTile(leading: Text('🌹', style: TextStyle(fontSize: 25)), title: Text('Rose'), trailing: Text('10 coins')),
      const ListTile(leading: Text('❤️', style: TextStyle(fontSize: 25)), title: Text('Heart'), trailing: Text('50 coins')),
      const ListTile(leading: Text('💎', style: TextStyle(fontSize: 25)), title: Text('Diamond'), trailing: Text('100 coins')),
      const Padding(
        padding: EdgeInsets.only(top: 12),
        child: Text('Real purchases, host earnings and withdrawals will need secure payment and backend integration.',
          style: TextStyle(color: Colors.black54)),
      ),
    ],
  );
}

class ProfilePage extends StatelessWidget {
  const ProfilePage({super.key});
  @override
  Widget build(BuildContext context) => const Center(
    child: Column(mainAxisSize: MainAxisSize.min, children: [
      CircleAvatar(radius: 42, child: Icon(Icons.person, size: 42)),
      SizedBox(height: 12),
      Text('JIMY LIVE Member', style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold)),
      SizedBox(height: 6),
      Text('Profile settings coming soon'),
    ]),
  );
}
