import 'package:flutter_test/flutter_test.dart';

import 'package:coffee_pass_partner/data/redemption_repository.dart';
import 'package:coffee_pass_partner/models/redeem_code.dart';
import 'package:coffee_pass_partner/models/redemption.dart';
import 'package:coffee_pass_partner/utils/format.dart';

void main() {
  group('RedeemCode.tryParse', () {
    test('reads codes in the customer app format', () {
      // As SubscriptionRepository.issueRedeemToken in apps/customer makes it.
      final code = RedeemCode.tryParse(
        'coffeepass:v1:sub_1766140000000000:q3Jx-8_Zt0aLmN1p',
      );
      expect(code?.subscriptionId, 'sub_1766140000000000');
      expect(code?.nonce, 'q3Jx-8_Zt0aLmN1p');
    });

    test('rejects other QR codes', () {
      for (final scannedText in [
        '',
        'https://example.com',
        'coffeepass:v1:sub_1',
        'coffeepass:v2:sub_1:nonce',
        'otherapp:v1:sub_1:nonce',
        'coffeepass:v1::nonce',
        'coffeepass:v1:sub_1:nonce:extra',
      ]) {
        expect(RedeemCode.tryParse(scannedText), isNull, reason: scannedText);
      }
    });
  });

  group('RedemptionRepository.redeem', () {
    test('accepts a code once', () async {
      final repository = RedemptionRepository(networkDelay: Duration.zero);
      final code = RedeemCode.tryParse('coffeepass:v1:sub_a:nonce1')!;

      final first = await repository.redeem(code);
      expect(first, isA<RedeemAccepted>());
      final second = await repository.redeem(code);
      expect(
        second,
        isA<RedeemRejected>().having(
          (result) => result.reason,
          'reason',
          RejectionReason.alreadyUsed,
        ),
      );
    });

    test('counts down cups, then refuses', () async {
      final repository = RedemptionRepository(networkDelay: Duration.zero);
      var cupsLeft = -1;
      for (var i = 0; ; i++) {
        final result = await repository.redeem(
          RedeemCode.tryParse('coffeepass:v1:sub_b:nonce$i')!,
        );
        if (result case RedeemAccepted(:final redemption)) {
          if (cupsLeft >= 0) expect(redemption.cupsLeft, cupsLeft - 1);
          cupsLeft = redemption.cupsLeft;
          continue;
        }
        expect(cupsLeft, 0);
        expect(
          result,
          isA<RedeemRejected>().having(
            (result) => result.reason,
            'reason',
            RejectionReason.noCupsLeft,
          ),
        );
        break;
      }
    });

    test('adds accepted cups to today\'s history', () async {
      final repository = RedemptionRepository(networkDelay: Duration.zero);
      final before = await repository.fetchTodayRedemptions();
      final result = await repository.redeem(
        RedeemCode.tryParse('coffeepass:v1:sub_c:nonce')!,
      );
      final after = await repository.fetchTodayRedemptions();
      expect(after, hasLength(before.length + 1));
      expect(after.first, (result as RedeemAccepted).redemption);
    });
  });

  test('formatTime pads hours and minutes', () {
    expect(formatTime(DateTime(2026, 12, 19, 9, 5)), '09:05');
    expect(formatTime(DateTime(2026, 12, 19, 23, 40)), '23:40');
  });
}
