import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../../models/payment.dart';
import '../../state/app_state.dart';
import '../../theme.dart';
import '../../utils/format.dart';
import '../../widgets/message_view.dart';

class PaymentsScreen extends StatefulWidget {
  const PaymentsScreen({super.key});

  static void open(BuildContext context) {
    Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const PaymentsScreen()));
  }

  @override
  State<PaymentsScreen> createState() => _PaymentsScreenState();
}

class _PaymentsScreenState extends State<PaymentsScreen> {
  late Future<List<Payment>> _payments;

  @override
  void initState() {
    super.initState();
    _payments = AppScope.read(context).fetchPayments();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Scaffold(
      body: CustomScrollView(
        slivers: [
          const CupertinoSliverNavigationBar(largeTitle: Text('Платежи')),
          SliverSafeArea(
            top: false,
            sliver: SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              sliver: FutureBuilder(
                future: _payments,
                builder: (context, snapshot) {
                  final payments = snapshot.data;
                  if (snapshot.hasError || payments == null) {
                    return SliverFillRemaining(
                      hasScrollBody: false,
                      child: snapshot.hasError
                          ? const MessageView(
                              icon: CupertinoIcons.wifi_slash,
                              text: 'Не удалось загрузить платежи.',
                            )
                          : const Center(child: CupertinoActivityIndicator()),
                    );
                  }
                  if (payments.isEmpty) {
                    return const SliverFillRemaining(
                      hasScrollBody: false,
                      child: MessageView(
                        icon: CupertinoIcons.creditcard,
                        text: 'Здесь появятся ваши платежи.',
                      ),
                    );
                  }
                  return SliverToBoxAdapter(
                    child: DecoratedBox(
                      decoration: cardDecoration(context),
                      child: Column(
                        children: [
                          for (final (index, payment) in payments.indexed) ...[
                            if (index > 0) const Divider(height: 1, indent: 16),
                            ListTile(
                              title: Text(
                                'Подписка «${payment.planTitle}»',
                                style: theme.textTheme.bodyLarge,
                              ),
                              subtitle: Text(
                                '${formatDate(payment.paidAt)} '
                                '${payment.paidAt.year}',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                              trailing: Text(
                                formatTenge(payment.amountTenge),
                                style: theme.textTheme.titleMedium,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}
