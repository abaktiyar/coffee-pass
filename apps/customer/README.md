# Coffee Pass for customers

Flutter iOS app: map and list of partner coffee shops, subscription plans, the
QR pass shown at the counter, and the profile. Data comes from the
[backend](../../backend) (Supabase); people sign in with email and password.
`--dart-define=SAMPLE_DATA=true` runs on the built-in sample data instead,
without an account or internet (the tests use the sample data too).

```sh
cd apps/customer
flutter pub get
flutter run          # simulator or a paired iPhone, real backend
flutter run --dart-define=SAMPLE_DATA=true   # sample data, no account
flutter test
```
