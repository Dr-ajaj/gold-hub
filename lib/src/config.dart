/// Hub server («قاعدة البيانات») on the developer's own Supabase account.
/// Publishable key only: safe in the app, all access is guarded by RLS.
const hubUrl = 'https://izvrjdxmwscsieykrrgl.supabase.co';
const hubPublishableKey = 'sb_publishable_SkDPCOrY7X7po4X52JOk5Q_H_VlCxG0';

/// Screenshot-only flag for previews: shows a screen without a server.
const previewScreen = String.fromEnvironment('PREVIEW');
