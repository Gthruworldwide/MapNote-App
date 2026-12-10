import 'dart:async';

import 'package:flutter.material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter.services.dart';

import '../../data/models/place.dart';
import '../../data/remote/auth_service.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../providers/app_providers.dart';
import '../home_screen_vm.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  late final StreamSubscription _locationSubscription;
  late final StreamSubscription _positionSubscription;
  bool _isCompassExpanded = false;
  bool _showSearch = false;
  String _searchQuery = '';
  TabController? _tabController;
  int _selectedIndex = 0;
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _initializeScreens();
    _locationSubscription = _buildContext.read<LocationHubProvider>().contextChanges
        .listen(_onContextChange);
    _positionSubscription = _buildContext
        .read<LocationHubProvider>()
        .getPositionStream(_onPositionUpdate);
  }

  @override
  void dispose() {
    _locationSubscription.cancel();
    _positionSubscription.cancel();
    super.dispose();
  }

  void _initializeScreens() {
    final hub = _buildContext.read<LocationHubProvider>();
    _tabController = TabController(vsync: this, length: hub.tabsLength);
    _tabController!.addListener(() {
      setState(() => _selectedIndex = _tabController!.index);
    });
  }

  void _onContextChange(dynamic change) {
    setState(() {
      if (change is DeviceLockEvent) {
        _handleDeviceLock(change);
      }
    });
  }

  void _handleDeviceLock(DeviceLockEvent event) {
    if (event.locked) {
      ref.read(authServiceProvider).signOut();
    }
  }

  void _onPositionUpdate(Position position) {
    if (!mounted) return;
    setState(() {});
  }

  // COMPASS BUTTON TOGGLE
  void _toggleCompass() {
    setState(() => _isCompassExpanded = !_isCompassExpanded);
    if (_isCompassExpanded) {
      _trackCompassOpened();
    }
  }

  void _trackCompassOpened() {
    ref.read(analyticsServiceProvider).logCompassOpened();
  }

  // SEARCH FUNCTIONALITY
  void _onSearchChanged(String query) {
    setState(() => _searchQuery = query);
  }

  void _onSearchSubmitted(String query) {
    _onSearchChanged(query);
    // Perform search
    _searchPlaces(query);
  }

  void _onClearSearch() {
    setState(() {
      _searchQuery = '';
      _focusNode?.unfocus();
    });
  }

  Future<void> _searchPlaces(String query) async {
    if (query.isEmpty) return;
    // Search implementation
  }

  // NAVIGATION BAR
  void _onTabChanged(int index) {
    setState(() => _selectedIndex = index);
    _tabController!.animateTo(index);
  }

  // BOTTOM SHEET ACTIONS
  void _openOfflineCompass() {
    setState(() => _isCompassExpanded = true);
    _trackCompassOpened();
  }

  // SETTINGS NAVIGATION
  Future<void> _openSettings() async {
    final navigator = Navigator.of(context);
    await navigator.push(
      MaterialPageRoute<void>(builder: (_) => const SettingsScreen()),
    );
  }

  // ADD LOCATION SHEET
  Future<void> _openAddLocationSheet() async {
    final navigator = Navigator.of(context);
    await navigator.push(
      MaterialPageRoute<void>(builder: (_) => const AddLocationSheet()),
    );
  }

  // PERMISSION HANDLING
  bool _checkPermissions() {
    // Permission check implementation
    return true;
  }

  // BIDI TEXT HELPER
  TextDirection _directionForLocale(BuildContext context) {
    return Directionality.of(context);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context)!;
    final hub = ref.watch(LocationHubProvider);

    // Bidi text isolation for mixed Arabic/numeric content
    final textDirection = _directionForLocale(context);

    return Scaffold(
      key: _scaffoldKey,
      drawer: _buildDrawer(context),
      appBar: _buildAppBar(context, l10n),
      body: _buildBody(context, l10n, hub),
      bottomNavigationBar: _buildBottomNav(context, l10n),
      floatingActionButton: _buildFloatingActionButton(context, l10n),
      floatingActionButtonLocation:
          FloatingActionButtonLocation.endFloat,
    );
  }

  // ... rest of widget build method with all the UI components
  // including the compass button with SvgPicture.asset
}