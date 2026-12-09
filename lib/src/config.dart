/// Hub server («قاعدة البيانات») on the developer's own Supabase account.
/// Publishable key only: safe in the app, all access is guarded by RLS.
const hubUrl = 'https://izvrjdxmwscsieykrrgl.supabase.co';
const hubPublishableKey = 'sb_publishable_SkDPCOrY7X7po4X52JOk5Q_H_VlCxG0';

/// Screenshot-only flag for previews: shows a screen without a server.
const previewScreen = String.fromEnvironment('PREVIEW');

/// Hidden path of the hub on the public site (GitHub Pages of
/// Dr-ajaj/dr-ajaj.github.io): download page, latest.json, dl/ and the PWA
/// under app/. Approved 2026-12-09: the link is not secret, login guards it.
const sitePath = 'h-7xurd54edw';
const siteBase = 'https://dr-ajaj.github.io/$sitePath/';
