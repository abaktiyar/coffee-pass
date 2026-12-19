/// Where the app's data comes from.
library;

/// The Coffee Pass Supabase project (backend/). The publishable key is public
/// by design: what it may read and do is limited by the database's rules.
const supabaseUrl = 'https://cvxpakjagdwvncbhtqxr.supabase.co';
const supabasePublishableKey = 'sb_publishable_yPzfXZLoghOVJZJcRaFHyw_cHgWPDvp';

/// `flutter run --dart-define=SAMPLE_DATA=true` runs on the built-in sample
/// customers instead, without an account or internet (handy for design work
/// and the iOS Simulator).
const useSampleData = bool.fromEnvironment('SAMPLE_DATA');
