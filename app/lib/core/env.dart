/// Configuración inyectada en la compilación (--dart-define). Nunca van claves privadas acá:
/// la clave `anon` es pública por diseño; la protección real son las políticas RLS.
class Env {
  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const supabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');
  static bool get configured => supabaseUrl.isNotEmpty && supabaseAnonKey.isNotEmpty;
}
