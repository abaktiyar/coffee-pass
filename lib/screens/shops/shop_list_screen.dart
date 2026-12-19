import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../../state/app_state.dart';
import '../../theme.dart';
import '../../widgets/app_button.dart';
import '../../widgets/message_view.dart';
import '../../widgets/pressable.dart';
import '../../widgets/shop_card.dart';
import 'shop_detail_screen.dart';

class ShopListScreen extends StatefulWidget {
  const ShopListScreen({super.key});

  @override
  State<ShopListScreen> createState() => _ShopListScreenState();
}

class _ShopListScreenState extends State<ShopListScreen> {
  final _searchController = TextEditingController();
  bool _openNowOnly = false;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final textTheme = Theme.of(context).textTheme;
    final colors = Theme.of(context).colorScheme;
    final query = _searchController.text.trim().toLowerCase();
    final now = DateTime.now();
    final shops = state.shopsByDistance
        .where(
          (shop) =>
              (!_openNowOnly || shop.isOpenAt(now)) &&
              (shop.name.toLowerCase().contains(query) ||
                  shop.address.toLowerCase().contains(query)),
        )
        .toList();

    final Widget results;
    if (state.shops.isEmpty && state.isLoadingShops) {
      results = const SliverFillRemaining(
        hasScrollBody: false,
        child: Center(child: CupertinoActivityIndicator()),
      );
    } else if (state.shops.isEmpty && state.shopsError != null) {
      results = SliverFillRemaining(
        hasScrollBody: false,
        child: MessageView(
          icon: CupertinoIcons.wifi_slash,
          text: state.shopsError!,
          action: AppButton(label: 'Повторить', onPressed: state.loadShops),
        ),
      );
    } else if (shops.isEmpty) {
      results = const SliverFillRemaining(
        hasScrollBody: false,
        child: MessageView(
          icon: CupertinoIcons.search,
          text: 'Ничего не найдено. Попробуйте изменить запрос или фильтр.',
        ),
      );
    } else {
      results = SliverList.separated(
        itemCount: shops.length,
        separatorBuilder: (_, _) => const SizedBox(height: 12),
        itemBuilder: (context, index) {
          final shop = shops[index];
          return ShopCard(
            shop: shop,
            distanceMeters: state.distanceTo(shop),
            onTap: () => ShopDetailScreen.open(context, shop),
          );
        },
      );
    }

    return CustomScrollView(
      physics: const AlwaysScrollableScrollPhysics(
        parent: BouncingScrollPhysics(),
      ),
      slivers: [
        CupertinoSliverNavigationBar.search(
          largeTitle: const Text('Кофейни'),
          transitionBetweenRoutes: false,
          searchField: CupertinoSearchTextField(
            controller: _searchController,
            placeholder: 'Название или адрес',
            onChanged: (_) => setState(() {}),
          ),
        ),
        CupertinoSliverRefreshControl(onRefresh: state.loadShops),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Pressable(
                  onTap: () => setState(() => _openNowOnly = !_openNowOnly),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 9,
                    ),
                    decoration: BoxDecoration(
                      color: _openNowOnly ? colors.primary : colors.surface,
                      borderRadius: BorderRadius.circular(20),
                      boxShadow: AppShadows.card,
                    ),
                    child: Text(
                      'Открыто сейчас',
                      style: textTheme.labelMedium?.copyWith(
                        color: _openNowOnly
                            ? colors.onPrimary
                            : colors.onSurface,
                      ),
                    ),
                  ),
                ),
                if (!state.isLoadingShops &&
                    state.userLocation == null &&
                    state.shops.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(
                    'Геопозиция недоступна, поэтому расстояние до кофеен не '
                    'показано.',
                    style: textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        SliverSafeArea(
          top: false,
          sliver: SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            sliver: results,
          ),
        ),
      ],
    );
  }
}
