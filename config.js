// Koppeling met Supabase. Deze twee waarden zijn bedoeld om publiek te zijn:
// de gegevens zelf zijn afgeschermd met inloggen en row level security (zie supabase/schema.sql).
// Zet hier NOOIT de service_role key of een Anthropic API-sleutel in.
window.SPRINTBORD_CONFIG = {
  supabaseUrl: "",       // Supabase > Project Settings > API > Project URL
  supabaseAnonKey: "",   // Supabase > Project Settings > API > anon / publishable key
  assistant: false       // zet op true nadat de Edge Function "planner" is uitgerold (README, stap 5)
};
