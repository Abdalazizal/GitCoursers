import '../core/knowledge/knowledge_document_sync_coordinator.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import '../core/storage/local_store.dart';
import '../features/security/app_lock_gate.dart';
import '../features/auth/auth_gate.dart';
import '../features/home/home_screen.dart';
import '../core/security/academy_firebase.dart';
import 'appearance.dart';
import 'motion_prefs.dart';
import 'performance_profile.dart';
import 'widgets/academy_scroll_behavior.dart';
import 'widgets/horizon_motion_list.dart';
import '../core/security/access_policy.dart';
import 'package:firebase_core/firebase_core.dart';
import '../core/academy/curriculum_workspace_sync.dart';
import '../core/knowledge/knowledge_preferences_coordinator.dart';

class SmartHorizonsApp extends StatefulWidget {
  const SmartHorizonsApp({super.key});
  @override
  State<SmartHorizonsApp> createState() => _SmartHorizonsAppState();
}

class _SmartHorizonsAppState extends State<SmartHorizonsApp>
    with WidgetsBindingObserver {
  LocalStore? _syncStore;
  Timer? _curriculumTimer;
  Timer? _knowledgeTimer;
  Timer? _curriculumDebounce;
  String? _observedNodes, _observedLinks;
  bool _syncInFlight = false, _appActive = true;
  void _onCurriculumDataChange() {
    final store = _syncStore;
    if (store == null) return;
    final n = store.read('academy_curriculum_nodes_v1'),
        l = store.read('academy_prerequisite_links_v1');
    if (n == _observedNodes && l == _observedLinks) return;
    _observedNodes = n;
    _observedLinks = l;
    _curriculumDebounce?.cancel();
    _curriculumDebounce = Timer(const Duration(seconds: 15), () {
      unawaited(_syncWhenEnabled());
    });
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _storage = _initialize();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _appActive = state == AppLifecycleState.resumed;
    if (_appActive) {
      unawaited(_syncWhenEnabled());
      unawaited(_syncKnowledge());
    }
  }

  Future<void> _syncKnowledge() async {
    final store = _syncStore;
    if (store == null ||
        !_firebaseReady ||
        !mounted ||
        !_appActive ||
        _offlineGuest) {
      return;
    }
    try {
      await KnowledgePreferencesCoordinator.of(store)
          .tick(foreground: () => mounted && _appActive && _syncStore == store);
      await KnowledgeDocumentSyncCoordinator.of(store)
          .tick(foreground: () => mounted && _appActive && _syncStore == store);
    } catch (_) {/* Local state unavailable: do not initiate another write. */}
  }

  Future<void> _syncWhenEnabled() async {
    final store = _syncStore;
    if (_syncInFlight ||
        !_appActive ||
        store == null ||
        !_firebaseReady ||
        _offlineGuest) {
      return;
    }
    _syncInFlight = true;
    try {
      final key = await CurriculumWorkspaceSync.currentAutoSettingKey();
      if (store.read(key) == 'true') {
        await CurriculumWorkspaceSync(store).sync();
      }
    } catch (_) {
      /* Fail closed. Never erase local data when network/auth fails. */
    } finally {
      _syncInFlight = false;
    }
  }

  late Future<LocalStore> _storage;
  bool _cloudPending = true, _offlineGuest = false;
  int _startupGeneration = 0;
  Future<LocalStore>? _openingStore;
  Future<void>? _cloudInitialization;
  bool _guestAllowed = false;
  bool _firebaseReady = false;
  Timer? _storageTimer;
  Future<LocalStore> _openStore() {
    final result = Completer<LocalStore>();
    _storageTimer?.cancel();
    final timer = Timer(const Duration(seconds: 18), () {
      if (!result.isCompleted) {
        result.completeError(TimeoutException('انتهت مهلة فتح التخزين'));
      }
    });
    _storageTimer = timer;
    (_openingStore ??=
            LocalStore.open().onError((Object error, StackTrace stack) {
      _openingStore = null;
      Error.throwWithStackTrace(error, stack);
    }))
        .then((store) {
      if (!result.isCompleted) result.complete(store);
    }, onError: (Object error, StackTrace stack) {
      if (!result.isCompleted) result.completeError(error, stack);
    });
    return result.future.whenComplete(timer.cancel);
  }

  @override
  void dispose() {
    _startupGeneration++;
    _storageTimer?.cancel();
    _curriculumTimer?.cancel();
    _knowledgeTimer?.cancel();
    _curriculumDebounce?.cancel();
    _syncStore?.revision.removeListener(_onCurriculumDataChange);
    WidgetsBinding.instance.removeObserver(this);
    _appearance?.dispose();
    super.dispose();
  }

  Future<LocalStore> _initialize() async {
    final generation = ++_startupGeneration;
    final store = await _openStore();
    if (!mounted || generation != _startupGeneration) return store;
    final previous = _appearance;
    setState(() {
      _appearance = Appearance(store);
      _cloudPending = true;
      _firebaseReady = false;
    });
    // The listener is replaced on the next frame before disposing the old object.
    if (previous != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => previous.dispose());
    }
    _syncStore?.revision.removeListener(_onCurriculumDataChange);
    _syncStore = store;
    _observedNodes = store.read('academy_curriculum_nodes_v1');
    _observedLinks = store.read('academy_prerequisite_links_v1');
    store.revision.addListener(_onCurriculumDataChange);
    // Paint the local login first; cloud configuration is not a prerequisite
    // for painting the UI. No automatic guest entry on cloud failure.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && generation == _startupGeneration) {
        unawaited(_connectCloud());
      }
    });
    return store;
  }

  Future<void> _connectCloud() async {
    if (!mounted) return;
    final generation = ++_startupGeneration;
    setState(() {
      _cloudPending = true;
      _firebaseReady = false;
      _offlineGuest = false;
      _guestAllowed = false;
    });
    _curriculumTimer?.cancel();
    _knowledgeTimer?.cancel();
    var ready = false, guestAllowed = false;
    try {
      final initialization = _cloudInitialization ??=
          initializeAcademyFirebase().onError((Object error, StackTrace stack) {
        _cloudInitialization = null;
        Error.throwWithStackTrace(error, stack);
      });
      await initialization.timeout(const Duration(seconds: 8));
      ready = true;
    } on TimeoutException {
      // An underlying Firebase initialization may still finish. Never open
      // guest data during this ambiguous state; retry reuses the same future.
    } catch (_) {
      guestAllowed = Firebase.apps.isEmpty;
    }
    if (!mounted || generation != _startupGeneration) return;
    setState(() {
      _firebaseReady = ready;
      _cloudPending = false;
      _guestAllowed = guestAllowed;
    });
    if (ready) {
      _knowledgeTimer = Timer.periodic(
          const Duration(minutes: 2), (_) => unawaited(_syncKnowledge()));
      _curriculumTimer = Timer.periodic(
          const Duration(minutes: 2), (_) => unawaited(_syncWhenEnabled()));
    }
  }

  bool get _canOpenGuest => _guestAllowed && Firebase.apps.isEmpty;
  Appearance? _appearance;
  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _appearance ?? const AlwaysStoppedAnimation<double>(0),
        builder: (context, _) => MaterialApp(
          title: 'أكاديمية الآفاق الذكية للتعليم والتدريب الشامل',
          debugShowCheckedModeBanner: false,
          locale: const Locale('ar'),
          supportedLocales: const [Locale('ar'), Locale('en')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          theme: _appearance?.theme(Brightness.light) ??
              ThemeData(
                  useMaterial3: true,
                  brightness: Brightness.light,
                  fontFamily: Appearance.fontFamily),
          darkTheme: _appearance?.theme(Brightness.dark) ??
              ThemeData(
                  useMaterial3: true,
                  brightness: Brightness.dark,
                  fontFamily: Appearance.fontFamily),
          themeMode: _appearance?.mode ?? ThemeMode.system,
          themeAnimationDuration:
              _appearance?.performanceProfile == PerformanceProfile.smooth
                  ? Duration.zero
                  : const Duration(milliseconds: 180),
          builder: (context, child) {
            final system = MediaQuery.of(context);
            // Preserve OS accessibility scale instead of replacing it with the
            // user's in-app scale. Cap only to keep navigation accessible.
            final scale =
                (system.textScaler.scale(1) * (_appearance?.fontScale ?? 1))
                    .clamp(0.8, 2.4)
                    .toDouble();
            return ScrollConfiguration(
                behavior: const AcademyScrollBehavior(),
                child: PerformanceScope(
                    profile: _appearance?.performanceProfile ??
                        PerformanceProfile.smooth,
                    child: MotionScope(
                        prefs: _appearance?.motionPrefs ?? MotionPrefs.defaults,
                        child: Directionality(
                            textDirection: TextDirection.rtl,
                            child: MediaQuery(
                                data: system.copyWith(
                                    textScaler: TextScaler.linear(scale)),
                                child: child ?? const SizedBox.shrink())))));
          },
          home: FutureBuilder<LocalStore>(
              future: _storage,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return _StartupError(
                      onRetry: () => setState(() => _storage = _initialize()),
                      details: 'تعذر فتح التخزين المحلي. لم تُحذف البيانات.');
                }
                if (!snapshot.hasData || _appearance == null) {
                  return const _StartupLoading();
                }
                if (_offlineGuest && _canOpenGuest) {
                  return AppLockGate(
                      store: snapshot.data!,
                      child: HomeScreen(
                          store: snapshot.data!,
                          appearance: _appearance!,
                          canManageSections:
                              AccessPolicy.offline.canManageSections,
                          offlineMode: true,
                          onToggleTheme: () => _appearance!.update(
                              themeMode: _appearance!.mode == ThemeMode.dark
                                  ? ThemeMode.light
                                  : ThemeMode.dark),
                          accountActions: [
                            IconButton(
                                tooltip: 'العودة إلى تسجيل الدخول',
                                onPressed: _connectCloud,
                                icon: const Icon(Icons.login_rounded))
                          ]));
                }
                if (!_firebaseReady) {
                  return SignInScreen(
                      cloudAvailable: false,
                      connecting: _cloudPending,
                      notConfigured: !academyFirebaseConfigured,
                      unsupportedPlatform: !academyAccountsPlatformSupported,
                      onRetry: _cloudPending ? null : _connectCloud,
                      onGuest: !_cloudPending && _canOpenGuest
                          ? () => setState(() => _offlineGuest = true)
                          : null);
                }
                return AuthGate(
                    store: snapshot.data!,
                    appearance: _appearance!,
                    onToggleTheme: () => _appearance!.update(
                        themeMode: _appearance!.mode == ThemeMode.dark
                            ? ThemeMode.light
                            : ThemeMode.dark));
              }),
        ),
      );
}

class _StartupLoading extends StatelessWidget {
  const _StartupLoading();
  @override
  Widget build(BuildContext context) => const Scaffold(
          body: Center(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
        CircularProgressIndicator(),
        SizedBox(height: 20),
        Text('جارٍ تجهيز الأكاديمية...')
      ])));
}

class _StartupError extends StatelessWidget {
  const _StartupError({required this.onRetry, required this.details});
  final VoidCallback onRetry;
  final String details;
  @override
  Widget build(BuildContext context) => Scaffold(
      body: Center(
          child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.error_outline, size: 48),
                const SizedBox(height: 12),
                const Text('تعذّر بدء التطبيق'),
                SelectableText(details, textAlign: TextAlign.center),
                const SizedBox(height: 12),
                FilledButton(
                    onPressed: onRetry, child: const Text('إعادة المحاولة'))
              ]))));
}
