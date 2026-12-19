# Coffee Pass for partners

Flutter app for baristas at partner coffee shops, iPhone only for now: scan
the QR code from the customer app to give out a cup, and see today's cups.
Data comes from the [backend](../../backend) (Supabase). Baristas sign in with
the email and password the Coffee Pass team made for them in Supabase
(Authentication → Add user); the team then adds them to a shop with
`admin_set_staff`. `--dart-define=SAMPLE_DATA=true` runs on the sample
customers instead (the tests use them too).

```sh
cd apps/partner
flutter pub get
flutter run          # a paired iPhone; the simulator has no camera
flutter test
```

The iOS Simulator has no camera, so debug builds offer test codes instead:
a new customer code, the same code again, and someone else's QR code. These
are made up, so the real backend refuses them; use them with
`--dart-define=SAMPLE_DATA=true`.

Codes are read in the customer app's format, `coffeepass:v1:<subscription
id>:<nonce>`. The backend made each one, checks it and takes the cup in one
step: a code works once and for 60 seconds.
