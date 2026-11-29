/// Supabase project settings. The publishable key is meant to ship inside
/// client apps; protect data with Row Level Security policies, never by
/// hiding this key. Override at build time with --dart-define if needed.
const supabaseUrl = String.fromEnvironment(
  'SUPABASE_URL',
  defaultValue: 'https://gojickzddgcjlpkapjkd.supabase.co',
);
const supabasePublishableKey = String.fromEnvironment(
  'SUPABASE_PUBLISHABLE_KEY',
  defaultValue: 'sb_publishable_WU2E4mLxBHbvSX6RMZVzBw_v58pJdiA',
);

/// Google Cloud OAuth "Web application" client ID. Its client ID and secret
/// also go on the Supabase dashboard (Auth → Providers → Google). Android
/// additionally needs an "Android" OAuth client for this app's package name
/// and signing SHA-1, but that one is not referenced in code.
const googleWebClientId = String.fromEnvironment(
  'GOOGLE_WEB_CLIENT_ID',
  defaultValue:
      '979402840487-s6juhdnscuhsphenr3osratkgoe50vgg.apps.googleusercontent.com',
);
