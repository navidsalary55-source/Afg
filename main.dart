import 'package:flutter/material.dart' hide Text;
import 'i18n.dart';
import 'models.dart';
import 'screens.dart';
import 'store.dart';

const Color kPrimary = Color(0xFF0B6E7F);

/// ساخت «برنامه‌ی مدیر» جدا (فقط پنل): با --dart-define=ADMIN_ONLY=true
const bool kAdminOnly = bool.fromEnvironment('ADMIN_ONLY');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (kAdminOnly) {
    runApp(const AdminOnlyApp());
    return;
  }
  await L.i.load();
  await store.load();
  runApp(const AfghanDivarApp());
}

class AfghanDivarApp extends StatelessWidget {
  const AfghanDivarApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: L.i,
      builder: (context, _) => _app(),
    );
  }

  Widget _app() {
    return MaterialApp(
      key: ValueKey(L.i.lang),
      title: tr('افغان دیوار'),
      debugShowCheckedModeBanner: false,
      themeMode: ThemeMode.light,
      theme: ThemeData(
        useMaterial3: true,
        fontFamily: 'Vazirmatn',
        colorScheme: ColorScheme.fromSeed(seedColor: kPrimary),
        scaffoldBackgroundColor: const Color(0xFFF4F7F8),
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFFF4F7F8),
          surfaceTintColor: Colors.transparent,
          centerTitle: true,
        ),
        cardTheme: CardThemeData(
          elevation: 0,
          color: Colors.white,
          margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: const BorderSide(color: Color(0xFFE4E9EC)),
          ),
        ),
        navigationBarTheme: NavigationBarThemeData(
          backgroundColor: Colors.white,
          indicatorColor: kPrimary.withAlpha(30),
          height: 66,
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            minimumSize: const Size(0, 48),
          ),
        ),
      ),
      builder: (context, child) => Directionality(textDirection: L.i.dir, child: child!),
      home: L.i.chosen ? const Shell() : const LanguagePage(first: true),
    );
  }
}

class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> with WidgetsBindingObserver {
  int index = 0;
  int _lastTick = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    store.addListener(_onStore);
    if (store.chatReady) store.startPolling();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    store.removeListener(_onStore);
    store.stopPolling();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && store.chatReady) {
      store.startPolling();
    } else if (state == AppLifecycleState.paused) {
      store.stopPolling();
    }
  }

  void _onStore() {
    if (store.newMessageTick != _lastTick) {
      _lastTick = store.newMessageTick;
      if (index != 3 && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: const Text('پیام تازه دارید'),
          action: SnackBarAction(
              label: tr('مشاهده'), onPressed: () => setState(() => index = 3)),
        ));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: index,
        children: const [
          HomePage(),
          FavoritesPage(),
          SizedBox.shrink(),
          ChatsPage(),
          ProfilePage(),
        ],
      ),
      bottomNavigationBar: ListenableBuilder(
        listenable: store,
        builder: (context, _) => NavigationBar(
          selectedIndex: index,
          onDestinationSelected: (i) {
            if (i == 2) {
              openAddAd(context);
            } else {
              setState(() => index = i);
            }
          },
          destinations: [
            NavigationDestination(icon: const Icon(Icons.storefront_outlined), selectedIcon: const Icon(Icons.storefront), label: tr('آگهی‌ها')),
            NavigationDestination(icon: const Icon(Icons.bookmark_border), selectedIcon: const Icon(Icons.bookmark), label: tr('نشان‌شده')),
            NavigationDestination(icon: const Icon(Icons.add_circle_outline), selectedIcon: const Icon(Icons.add_circle), label: tr('ثبت آگهی')),
            NavigationDestination(
              icon: Badge(
                isLabelVisible: store.unread > 0,
                label: Text(fa(store.unread)),
                child: const Icon(Icons.chat_bubble_outline),
              ),
              selectedIcon: const Icon(Icons.chat_bubble),
              label: tr('پیام‌ها'),
            ),
            NavigationDestination(icon: const Icon(Icons.person_outline), selectedIcon: const Icon(Icons.person), label: tr('من')),
          ],
        ),
      ),
    );
  }
}


/// برنامه‌ی مدیر: فقط پنل مدیریت، با آیکون جدا روی صفحه‌ی گوشی
class AdminOnlyApp extends StatelessWidget {
  const AdminOnlyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'مدیریت افغان دیوار',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        fontFamily: 'Vazirmatn',
        colorScheme: ColorScheme.fromSeed(seedColor: kPrimary),
      ),
      builder: (context, child) =>
          Directionality(textDirection: TextDirection.rtl, child: child!),
      home: const AdminPanelPage(standalone: true),
    );
  }
}
