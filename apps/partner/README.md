# Coffee Pass for partners

Flutter app for baristas at partner coffee shops, iPhone only for now: scan
the QR code from the customer app to give out a cup, and see today's cups.
Runs on sample data until the [backend](../../backend) exists.

```sh
cd apps/partner
flutter pub get
flutter run          # a paired iPhone; the simulator has no camera
flutter test
```

The iOS Simulator has no camera, so debug builds offer test codes instead:
a new customer code, the same code again, and someone else's QR code.

Codes are read in the customer app's format, `coffeepass:v1:<subscription
id>:<nonce>`. Until the backend signs and checks them, every new code counts
as valid, and each code works once.
