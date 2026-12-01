/// Build-time configuration.
///
/// Google Drive backup needs the **Web application** OAuth client ID from
/// Google Cloud Console (APIs & Services → Credentials). It is not a secret.
/// Paste it below, or pass it at build time with
/// `--dart-define=GOOGLE_WEB_CLIENT_ID=...`. Leave empty to hide the feature.
const String googleWebClientId = String.fromEnvironment(
  'GOOGLE_WEB_CLIENT_ID',
  defaultValue: '443940135847-ot72inuq6dc8fk7jtkprv081vuji39uu.apps.googleusercontent.com',
);
