import 'dart:math';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../../services/location_service.dart';
import '../../state/app_state.dart';
import '../../theme.dart';
import '../../widgets/pressable.dart';
import '../../widgets/shop_card.dart';
import '../shops/shop_detail_screen.dart';

// The public OpenStreetMap tile servers don't allow production traffic:
// switch to a commercial tile provider (and its attribution) before release.
const _tileUrlTemplate = 'https://tile.openstreetmap.org/{z}/{x}/{y}.png';
const _tileAttribution = '© OpenStreetMap contributors';
const _userAgentPackageName = 'kz.coffeepass.coffeePass';

const _defaultZoom = 14.0;
// The map tiles are always light, so things drawn on the map keep light-mode
// colors in dark mode too.
const _onMapMutedColor = Color(0xFF6E6E73);
final _almatyCenter = LatLng(43.2380, 76.9450);

class MapScreen extends StatefulWidget {
  const MapScreen({super.key});

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  final _mapController = MapController();
  late final AppState _state;

  String? _selectedShopId;
  bool _isMapReady = false;
  bool _isLocating = false;

  /// Center on the user once their location arrives, unless they have
  /// already moved the map.
  bool _shouldCenterOnUser = true;

  @override
  void initState() {
    super.initState();
    _state = AppScope.read(context)..addListener(_centerOnUserOnce);
  }

  @override
  void dispose() {
    _state.removeListener(_centerOnUserOnce);
    _mapController.dispose();
    super.dispose();
  }

  void _centerOnUserOnce() {
    final userLocation = _state.userLocation;
    if (!_isMapReady || !_shouldCenterOnUser || userLocation == null) return;
    _shouldCenterOnUser = false;
    _mapController.move(userLocation, _defaultZoom);
  }

  Future<void> _showMyLocation() async {
    setState(() => _isLocating = true);
    await _state.refreshLocation();
    if (!mounted) return;
    setState(() => _isLocating = false);

    final userLocation = _state.userLocation;
    if (userLocation != null) {
      _mapController.move(
        userLocation,
        max(_mapController.camera.zoom, _defaultZoom),
      );
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Не удалось определить местоположение. '
          'Разрешите доступ к геопозиции в настройках.',
        ),
        action: SnackBarAction(
          label: 'Настройки',
          textColor: AppColors.caramel,
          onPressed: LocationService.openSettings,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final theme = Theme.of(context);
    final safePadding = MediaQuery.paddingOf(context);
    final userLocation = state.userLocation;
    final now = DateTime.now();
    final selectedShop = state.shops
        .where((shop) => shop.id == _selectedShopId)
        .firstOrNull;
    // The selected pin goes last so that it's drawn on top.
    final shopsInDrawOrder = [
      ...state.shops.where((shop) => shop != selectedShop),
      ?selectedShop,
    ];

    return Stack(
      children: [
        FlutterMap(
          mapController: _mapController,
          options: MapOptions(
            initialCenter: userLocation ?? _almatyCenter,
            initialZoom: _defaultZoom,
            minZoom: 10,
            maxZoom: 18,
            interactionOptions: const InteractionOptions(
              flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
            ),
            onMapReady: () {
              _isMapReady = true;
              _centerOnUserOnce();
            },
            onTap: (_, _) => setState(() => _selectedShopId = null),
            onPositionChanged: (_, hasGesture) {
              if (hasGesture) _shouldCenterOnUser = false;
            },
          ),
          children: [
            TileLayer(
              urlTemplate: _tileUrlTemplate,
              userAgentPackageName: _userAgentPackageName,
            ),
            if (userLocation != null)
              MarkerLayer(
                markers: [
                  Marker(
                    point: userLocation,
                    width: 20,
                    height: 20,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: AppColors.userLocation,
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 3),
                        boxShadow: const [
                          BoxShadow(color: Colors.black26, blurRadius: 6),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            MarkerLayer(
              markers: [
                for (final shop in shopsInDrawOrder)
                  Marker(
                    point: shop.location,
                    width: 52,
                    height: 52,
                    child: Semantics(
                      label: shop.name,
                      button: true,
                      child: GestureDetector(
                        key: ValueKey('shop-marker-${shop.id}'),
                        onTap: () {
                          setState(() => _selectedShopId = shop.id);
                          _mapController.move(
                            shop.location,
                            _mapController.camera.zoom,
                          );
                        },
                        child: _ShopPin(
                          isOpen: shop.isOpenAt(now),
                          isSelected: shop == selectedShop,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
        // Fades the map under the status bar so its icons stay legible.
        IgnorePointer(
          child: Container(
            height: safePadding.top + 24,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  theme.scaffoldBackgroundColor.withValues(alpha: 0.9),
                  theme.scaffoldBackgroundColor.withValues(alpha: 0),
                ],
              ),
            ),
          ),
        ),
        Positioned(
          left: 16,
          right: 16,
          bottom: safePadding.bottom + 12,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  // Required by the tile server.
                  Text(
                    _tileAttribution,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: _onMapMutedColor,
                      shadows: const [
                        Shadow(color: Colors.white, blurRadius: 4),
                      ],
                    ),
                  ),
                  const Spacer(),
                  Pressable(
                    onTap: _isLocating ? null : _showMyLocation,
                    child: Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surface,
                        shape: BoxShape.circle,
                        boxShadow: AppShadows.raised,
                      ),
                      child: _isLocating
                          ? const CupertinoActivityIndicator()
                          : Icon(
                              CupertinoIcons.location_fill,
                              size: 20,
                              color: theme.colorScheme.onSurface,
                              semanticLabel: 'Моё местоположение',
                            ),
                    ),
                  ),
                ],
              ),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 250),
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeInCubic,
                transitionBuilder: (child, animation) => FadeTransition(
                  opacity: animation,
                  child: SlideTransition(
                    position: Tween(
                      begin: const Offset(0, 0.25),
                      end: Offset.zero,
                    ).animate(animation),
                    child: child,
                  ),
                ),
                child: selectedShop == null
                    ? const SizedBox.shrink()
                    : Padding(
                        key: ValueKey(selectedShop.id),
                        padding: const EdgeInsets.only(top: 12),
                        child: DecoratedBox(
                          decoration: const BoxDecoration(
                            borderRadius: BorderRadius.all(Radius.circular(20)),
                            boxShadow: AppShadows.raised,
                          ),
                          child: ShopCard(
                            shop: selectedShop,
                            distanceMeters: state.distanceTo(selectedShop),
                            onTap: () =>
                                ShopDetailScreen.open(context, selectedShop),
                          ),
                        ),
                      ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Coffee-cup pin; closed shops are grey, the selected one is filled and
/// larger.
class _ShopPin extends StatelessWidget {
  const _ShopPin({required this.isOpen, required this.isSelected});

  final bool isOpen;
  final bool isSelected;

  @override
  Widget build(BuildContext context) {
    final color = isOpen ? AppColors.espresso : _onMapMutedColor;
    final size = isSelected ? 48.0 : 36.0;

    return Center(
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOutBack,
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: isSelected ? color : Colors.white,
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 2.5),
          boxShadow: const [
            BoxShadow(
              color: Color(0x402A1D15),
              blurRadius: 8,
              offset: Offset(0, 3),
            ),
          ],
        ),
        child: Icon(
          Icons.local_cafe_rounded,
          size: isSelected ? 22 : 17,
          color: isSelected ? Colors.white : color,
        ),
      ),
    );
  }
}
